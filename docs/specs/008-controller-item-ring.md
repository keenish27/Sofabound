# 008: Controller item ring (one ring, tap to open, tap to use)

Status: Built
Client: WoW Forever, Interface 16001
Version bump: minor (0.5.1 → 0.6.0)

## Goal
Give controller players a **ring**: a radial menu of their own items and spells (food, water,
potions, utility spells). They open it from an action bar slot, aim with the right stick, and
use the chosen entry, in or out of combat, without digging through bags.

**Terminology (user decision):** Couchcraft's feature is called a **ring** everywhere: player
text, commands, code, frame names, saved data. "Wheel" and "radial" only refer to Blizzard's own
Start-button wheel (`GamepadRadial`).

This is **part 1 of 3** (user decision):
1. **008 (this spec):** one ring (ring 1), opened from an action bar slot, used with a second
   tap. Contents are filled with slash commands.
2. Later spec: adding, removing and reordering ring entries with the controller.
3. Later spec: several rings (e.g. "Food", "Utility"), each with its own macro/binding, plus
   bumper paging between rings while one is open.

Only ring 1 exists in this spec, but **everything is built for many rings** (see "Built for
many rings"). Adding another ring (e.g. `Food`) later must not need renames, a saved-data migration, or a rewrite of
the ring code.

## User stories
- As a controller player, I put the "CC Ring 1" macro on any action bar slot. Tapping
  that slot opens my ring, I aim at food with the right stick, tap the slot again, and I eat.
- As a controller player in combat, I can open the ring and drink a healing potion the same way.
- As a controller player, I can back out with B, or by tapping again with the stick centered,
  and nothing is used.
- As any player, I fill the ring with `/cc ring add <item or spell>` and see what's in it with
  `/cc ring list`.
- As any player, every Couchcraft command works with both `/cc` and `/couchcraft`.
- As a mouse-and-keyboard player, nothing changes unless I place the macro.

## Behavior

### Why tap-tap instead of hold-and-release (user decision)
- The user wants the ring on an **action bar slot**, not a key binding.
- An action bar slot holding a macro fires once per press: on key down or key up depending on
  `ActionButtonUseKeyDown`, never both. Press-and-hold release only exists for empower spells
  (`pressAndHoldAction`, `SecureTemplates.lua:802`).
- So "hold the slot, release to use" can't work from a slot. Instead: **tap to open, aim,
  tap the same slot again to use.**
- Blizzard's Start-button wheel acts when the stick returns to center. Couchcraft can't: using
  an item or spell in combat needs a hardware-event click. The second tap is that click.

### Opening and using
1. The player runs `/cc ring macro` (out of combat). Couchcraft creates, or reuses, an
   **account macro** named `CC Ring 1` whose body clicks ring 1's secure button
   (`/click CouchcraftRing1 ...`), and puts it on the cursor (`PickupMacro`) so the player can
   drop it on any action bar slot. If all account macro slots are full, print why and stop.
   Running it again reuses the existing macro, rewriting its body if it changed.
2. **First tap** (ring closed): the ring appears centered on screen. Nothing is used.
   - Empty ring: the ring doesn't open; print once per tap (from an insecure path, e.g.
     `PostClick`): "Ring 1 is empty. Add items with /cc ring add."
   - Setting off: the tap does nothing.
3. **Aiming:** while open, the right stick highlights the slice it points at. The center of the
   ring shows the highlighted entry's name. With the stick centered (inside a dead zone),
   nothing is highlighted and the center shows nothing (or a short hint, task's choice).
4. **Second tap** (ring open):
   - stick pointing at a slice → that item or spell is used, and the ring closes;
   - stick centered → the ring closes, nothing is used.
   The slice is decided from the stick at the moment of the second tap, inside the secure
   snippet, so what's used always matches the stick, even in combat.
5. **B** while open closes the ring; nothing is used.
6. Using does exactly what using the item from the bag, or casting the spell from the spellbook,
   does (targeting rules, cooldowns, errors such as "Can't do that while moving" come from the
   game).
7. **Only one ring is open at a time.** Opening a ring closes any other open ring first. With
   one ring this never happens yet, but the open/close logic is written for it.

### Ring layout and look
- Slices grow with the contents, **1 to 8 slices** (user decision), evenly spaced around the
  circle, first slice at the top, going clockwise. Each slice covers 360°/N.
- Each slice shows (user decision):
  - the item or spell icon;
  - for items, the bag count (`C_Item.GetItemCount`);
  - a cooldown swipe;
  - **greyed out** when unusable: no items left in bags, spell not known/usable, or on cooldown.
    Greyed slices can still be selected; using them just gives the game's normal error.
- The highlighted slice is clearly marked (glow or brighter border, task's choice). The center
  shows the highlighted entry's name.
- Couchcraft's own frames and textures. Look roughly like Blizzard's Start-button wheel if its
  art atlases are usable (check with `C_Texture.GetAtlasInfo`, as in spec 007), otherwise a
  plain dark circle. Exact look is checked in game.

### Closing automatically (user decision)
- Out of combat: the ring closes when a game window opens (bags, map, game menu, character,
  etc.; the task picks a practical signal such as `UIParent` special-frame visibility or the
  relevant open events) and on death, entering a vehicle, a pet battle, or a cinematic.
- In combat: insecure code can't hide a protected frame. Death, vehicle and pet battle close
  it through a secure state driver (`RegisterStateDriver` with `[@player,dead][vehicleui][petbattle]`;
  a bare `[dead]` checks the target, which blocked rings near a lootable corpse until 2026-12-08,
  or the task's equivalent). Window-open and cinematic closing wait: B or a second tap still
  close it, and anything still pending closes at `PLAYER_REGEN_ENABLED`.
- Logout/reload: the ring starts closed.

### Slash commands (user decision)
- **`/cc` is a second name for `/couchcraft`** (`SLASH_COUCHCRAFT2 = "/cc"`). It works for
  **every** Couchcraft command, existing ones included (`help`, `settings`, `version`), not just
  rings. `/couchcraft` keeps working.
- The help list (`/cc help`) shows commands as `/cc <command>` and mentions once that
  `/couchcraft` works too.
- If the client or another addon already owns `/cc`, `/couchcraft` still works; Couchcraft
  doesn't try to take `/cc` back (see Open questions).

Ring commands, all under `ring`. The syntax names the ring by its ID:
`/cc ring [ID] <subcommand> [args]`, e.g. `/cc ring 1 add ...` or `/cc ring Food list`
(user decision). `ID` is optional and defaults to **`1`**.
- **Ring IDs are alphanumeric** (see "Ring IDs" below).
- The word after `ring` is a subcommand if it's one of the reserved names (`add`, `remove`,
  `list`, `clear`, `macro`, `help`, case-insensitive); otherwise it's read as a ring ID. A
  ring ID that isn't valid gets an error that names the ID rules.
- **Only one ring is allowed in this spec** (user decision): ring `1`. Any other valid ID
  (`/cc ring Food add ...`) is refused with "Only ring 1 is available for now." and nothing is
  saved. A later spec lifts this and adds creating, renaming and deleting rings.
- `add <item or spell>`: accepts an item link, a spell link, an item ID (`item:12345` or a
  number), or a name. Names are looked up first among items in the player's bags, then in the
  player's known spells. Appends to the next slice. Refused with a message when the ring
  already has 8, when it's already in that ring, or when nothing matches. Item data may not be
  cached yet (`C_Item` returns nil): request it and finish the add when it loads, or ask the
  player to retry (task decides; must not error).
- `remove <slice>`: removes that slice; later slices move up.
- `list`: prints each slice number, its name and kind (item/spell).
- `clear`: empties the ring.
- `macro`: see "Opening and using" step 1.
- `ring` with no or unknown arguments prints these subcommands.
- **Editing is refused in combat** with a message ("Can't change rings in combat.").
  `list` works in combat.
- After any change, that ring's secure button attributes and slice layout are rebuilt (out of
  combat only).

### Ring IDs (user decision)
- A ring ID is **1 to 8 ASCII letters and digits** (`^[A-Za-z0-9]+$` in Lua, written out
  rather than `%w` so locale can't widen it), e.g. `1`, `Food`, `Pots2`. **No spaces** (user
  decision): `Food` is valid, `Food Yum` is not. No symbols either, so an ID is safe inside
  global frame names, `/click` targets and macro names.
- Because IDs never contain spaces, the command parser reads exactly one word after `ring` as
  the ID. `/cc ring Food Yum add bread` reads `Food` as the ID and `Yum` as the subcommand, which
  isn't one, so it prints the ring usage, noting that ring IDs can't contain spaces. It never
  joins words into an ID. Any later command that creates or renames a ring must apply the same
  rule.
- **Case-insensitive**: `food`, `Food` and `FOOD` are the same ring. The ID is stored and
  shown with the capitalization it was created with; lookups compare lowercased.
- The reserved subcommand names (`add`, `remove`, `list`, `clear`, `macro`, `help`) can't be
  ring IDs.
- **Why 8 characters:** WoW macro names are limited to 16 characters (Blizzard's macro popup,
  unverified on Forever, see Open questions). The macro is named `CC Ring <ID>` (8 + up to 8).
  The earlier draft's `Couchcraft Ring 1` was already 17 characters, so the macro prefix is
  shortened to `CC Ring`.
- The one ring in this spec has ID `1`.

### Built for many rings (user decision)
- **One ring = one instance** of a generic ring object, created from a ring ID:
  `ns.Ring.New(ringID)` or similar, held in a registry keyed by the lowercased ring ID. No
  module-level "the ring" state; every frame, attribute, binding and saved-data access goes
  through the instance or its ring ID. This spec creates ring `1` only.
- **Names derive from the ring ID** (as stored), with one pattern each:

  | Thing | Pattern | Ring `1` | A later ring `Food` |
  |---|---|---|---|
  | Secure button (global, for `/click`) | `CouchcraftRing<ID>` | `CouchcraftRing1` | `CouchcraftRingFood` |
  | Ring frame (global only if a WoW API needs it) | `CouchcraftRing<ID>_Frame` | `CouchcraftRing1_Frame` | `CouchcraftRingFood_Frame` |
  | Close button bound to B (global, for `SetBindingClick`) | `CouchcraftRing<ID>_Close` | `CouchcraftRing1_Close` | `CouchcraftRingFood_Close` |
  | Account macro (≤ 16 chars) | `CC Ring <ID>` | `CC Ring 1` | `CC Ring Food` |
  | Player-facing name | `Ring <ID>` | `Ring 1` | `Ring Food` |

  IDs are unique case-insensitively, and IDs can't contain `_`, so every suffix starts with
  `_`: no ring's name can match another ring's button, frame or close button (e.g. ID `1Close`
  gives `CouchcraftRing1Close`, never `CouchcraftRing1_Close`). Any other Couchcraft ring global
  (e.g. a shared header, if it ever needs a name) uses `CouchcraftRing_<Name>`. `Ring.New`
  refuses to create a ring whose global names already exist. (Security review of T5,
  user decision 2026-11-26.)
  Renaming a ring (later spec) will need new frames and a new macro; that's for that spec.

- **Modules use `Ring` names, not feature-specific ones.** Suggested split (the task planner
  may refine it):
  - `RingMath.lua` (pure): stick x/y → slice for N slices; slice layout positions.
  - `RingData.lua` (pure): reading/writing a ring's entries by ring ID, validation, add/remove/
    clear rules, the usable/grey decision from given inputs.
  - `RingCommands.lua` (mostly pure): parsing `ring [ID] <subcommand>`, ring ID validation.
  - `Ring.lua` (WoW glue): the ring instance (frames, secure button, snippet, display updates).
  - `Rings.lua` (WoW glue): registry, creating rings from saved data, "only one open", combat
    catch-up, settings on/off, the macro.
- **Saved data is a list of rings** (see Data). Spec 3 adds rings by appending; spec 2 edits a
  ring's `slices` in place.
- Wording such as "Ring 1 is empty" uses the ring's display name, so other rings get correct
  messages for free.

### How it should be built (from reading Blizzard's exported UI code)
- **Own ring, not Blizzard's wheel.** Don't touch `Blizzard_Gamepad/UI/Radials/GamepadRadial.lua`,
  don't add pages to it, and don't call `GamepadMode.CreateBindingGroup` / `AddAxisBinding` or
  anything else in Blizzard's shared controller state (CLAUDE.md rule). Don't inherit Blizzard's
  radial templates. (Changed by spec 023 on 2026-11-30, user decision: one camera hold frame may use
  `RadialWheelFrameTemplate`. Its rules are in that spec.)
- **Secure button** `CouchcraftRing<ID>`: a `SecureActionButtonTemplate` wrapped by a
  `SecureHandler` (`SecureHandlerWrapScript` on `OnClick`, or `SecureHandlerClickTemplate`;
  task's choice).
  - Out of combat, Couchcraft stores each slice's action on the button as attributes (e.g.
    `slice-N-type` = `item`/`spell`, `slice-N-value` = `item:ID` / spell ID) and the slice count.
  - The pre-click snippet: if closed → close any other open ring, show this ring's frame, bind
    B, set the button to do nothing this click. If open → read the right stick with
    `GetGamePadState()`, pick the slice with the shared angle math, copy that slice's
    attributes into `type` / `item` / `spell` (or clear `type` for "nothing"), hide the ring and
    unbind B. The secure template then performs the action from the same hardware click.
  - "Close any other open ring" needs the snippet to reach the other rings in secure code
    (e.g. all ring buttons framerefs on one shared secure header). The task designs this so a
    new ring only registers itself with the header.
  - **`/click` passes `down = false`** (`SlashCommands.lua:726`). With
    `ActionButtonUseKeyDown` on, a secure action button ignores that click unless it acts on
    key up. Set `useOnKeyDown = false` on the button, or have the macro pass the down flag; the
    task verifies which works with both CVar values.
- **One angle function.** The slice picked by the snippet and the slice highlighted by the
  insecure overlay must use the same math (dead zone, top = slice 1, clockwise, slice width
  360°/N). Keep it in `RingMath` (unit-tested) and generate or share the snippet's copy from the
  same source string so they can't drift.
- **Live highlight** is insecure display only: an unprotected child frame reading the stick
  (e.g. `OnGamepadStick` via `EnableGamePadStick`, or `OnUpdate` with
  `C_GamePad.GetDeviceMappedState()`) and updating the highlight and center text. It never
  changes attributes.
- **Stick data shape** (from `Blizzard_GamepadSharedUtility/InputBindingStack/InputAxisBinding.lua`):
  `state.stickCount`, `state.sticks[i]` with at least `len`; the right stick is the one whose
  `C_GamePad.StickIndexToConfigName(i - 1)` is `"Camera"`. Whether `x`/`y` (or an angle) are
  present, and whether `StickIndexToConfigName` is reachable from the restricted environment,
  is unverified (see Open questions). If the snippet can't look the name up, the task picks the
  stick index out of combat and stores it as an attribute.
- **Camera:** try to keep the right stick from turning the camera while a ring is open
  (e.g. the ring frame calls `EnableGamePadStick(true)` through its handle, if that captures
  the stick). If it can't be done on Forever, **ship anyway** and record it (user decision). Spec 023 replaced
  this fix's stick handler, which also stopped the left stick (2026-11-30).
- **B to close:** the snippet uses `SetBindingClick` on a Couchcraft-owned handle to bind
  `PAD2` to the ring's `CouchcraftRing<ID>_Close` button while open, and clears it on close.
  (Spec 023, 2026-11-30: only when Blizzard's action bar buttons can't be watched. Otherwise, a
  press on one closes the ring, and B does its normal action too.)
  Never via Blizzard's binding manager.
- **Display updates** (counts, cooldowns, grey state, icons) are insecure and may run in combat;
  they change only textures and font strings. Showing/hiding, slice layout and attributes are
  secure or out-of-combat only.
- Pure logic stays out of WoW API calls (CLAUDE.md). Hook in via `ns.OnInitialize`,
  `ns.RegisterEvent`, `ns.RegisterSlashCommand`.

### Settings
- New checkbox on the Couchcraft settings page (spec 005): **"Controller item rings"**,
  tooltip "Tap a CC Ring macro on an action bar to open that ring.",
  default **on**, no parent. Bound to `CouchcraftDB.rings.enabled`, variable
  `COUCHCRAFT_RINGS_ENABLED`, following the rules at the top of `Settings.lua`.
  One switch for all rings.
- Off: taps do nothing and no ring opens; an open ring closes (out of combat; in combat at
  `PLAYER_REGEN_ENABLED`). Macros and contents are kept.

## Data & SavedVariables
- `CouchcraftCharDB.rings` (per character, user decision):
  ```lua
  rings = {
    list = {                       -- ordered (paging order in a later spec)
      {
        id = "1",                  -- ring ID, a string, as created
        slices = {                 -- ordered, max 8
          { kind = "item",  id = 12345 },
          { kind = "spell", id = 678 },
        },
      },
    },
  }
  ```
  Default: `{ list = { { id = "1", slices = {} } } }`. Rings are looked up by lowercased `id`;
  the list order is kept for later paging.
- `CouchcraftDB.rings.enabled` (account): default `true`.
- Upgrade: both are new; defaults merge on `ADDON_LOADED` as usual. Saved entries with an
  unknown `kind`, a non-number `id`, or past slice 8 are dropped quietly on load. A ring
  record with a missing or invalid `id`, or a duplicate (case-insensitive) of an earlier one,
  is ignored. Valid rings other than `1` found in saved data are kept untouched but not created
  (future-proof, no data loss). If no ring `1` exists, it's added.
- Macros live in the game's account macros, not in SavedVariables.

## Events / APIs involved
- `CreateFrame` with `SecureActionButtonTemplate`, `SecureHandlerWrapScript` /
  `SecureHandlerClickTemplate`, `SecureHandlerBaseTemplate` (shared header), `SetFrameRef`,
  `RegisterStateDriver`, `SecureHandlerStateTemplate`.
- Restricted environment: `GetGamePadState()`, `math`, handle `SetAttribute`, `Show`/`Hide`,
  `SetBindingClick` / `ClearBindings`, `EnableGamePadStick`
  (`Blizzard_RestrictedAddOnEnvironment/RestrictedEnvironment.lua:180`,
  `RestrictedFrames.lua:522-644`).
- `C_GamePad.GetDeviceMappedState`, `C_GamePad.StickIndexToConfigName`, `OnGamepadStick` script.
- `CreateMacro`, `EditMacro`, `GetMacroIndexByName`, `GetNumMacros`, `PickupMacro`,
  `MAX_ACCOUNT_MACROS` (Forever names unverified; the task checks the export).
- `C_Item.GetItemInfo`, `C_Item.GetItemCount`, `C_Item.GetItemIconByID`,
  `C_Item.GetItemCooldown` (or Forever equivalent), `GET_ITEM_INFO_RECEIVED` /
  `ITEM_DATA_LOAD_RESULT`.
- `C_Spell.GetSpellInfo`, `C_Spell.GetSpellCooldown`, `C_Spell.IsSpellUsable`, a "spell known"
  check (`C_SpellBook.IsSpellKnown` or equivalent; unverified).
- `BAG_UPDATE_DELAYED`, `SPELL_UPDATE_COOLDOWN`, `BAG_UPDATE_COOLDOWN`, `SPELLS_CHANGED`,
  `PLAYER_REGEN_DISABLED` / `PLAYER_REGEN_ENABLED`, `CINEMATIC_START`, `PLAY_MOVIE`.
- `C_Texture.GetAtlasInfo` for optional art.
- `SLASH_COUCHCRAFT2` / `SlashCmdList.COUCHCRAFT` for `/cc` (in `Core.lua`).
- Every new global read goes in `.luacheckrc` deliberately; tests stub what they need.

## Combat & taint considerations
- **Tasks touching the secure button, snippet, shared header, state driver or bindings are
  `Sensitive: yes`.**
- Works in combat: open, aim, use, B-close and the state-driver closes all run in secure code
  from hardware clicks.
- Out of combat only: building a ring's attributes, slice count and layout, creating or
  editing a macro, slash edits, insecure hide.
- No writes to Blizzard's shared controller state, binding manager, `GamepadMode`, or
  Blizzard's wheel. B uses Couchcraft's own binding owner (precedent: spec 004).
- The macro's `/click` is the only bridge from Blizzard's action button to Couchcraft. It
  must not leave Blizzard's action bar code tainted: after using a ring, the rest of the
  action bar must keep working in combat (AC).
- Global names: `CouchcraftRing<ID>`, `CouchcraftRing<ID>_Close` and, only if needed,
  `CouchcraftRing<ID>_Frame` and the shared header (e.g. `CouchcraftRing_Header`). All
  `Couchcraft`-prefixed, per CLAUDE.md.

## Addon communication
None.

## Edge cases
- Item used up while the ring is open (last potion): the slice greys; selecting it gives the
  game's "no item" style error and nothing breaks.
- Item moved between bags: still works (used by item ID, not bag slot).
- Spell unlearned or not yet known (e.g. after respec): slice greys; `add` refuses unknown
  spells.
- The macro deleted by the player: taps do nothing; `/cc ring macro` recreates it.
- An old `CC Ring 1` macro with a stale body: `/cc ring macro` rewrites it.
- Macro on several slots: any of them opens or uses.
- First tap from one slot, second from another slot with the same macro: works (same button).
- Action bar page changes between taps (e.g. trigger released): the player may not reach the
  same slot; B or another slot with the macro still closes. Document in the test plan.
- Ring edited out of combat while open: the ring closes and rebuilds.
- Combat starts while the ring is open: it stays usable; the attributes were set before combat.
- `/reload` or login: ring closed, contents restored from `CouchcraftCharDB`.
- Item info not cached at login: icons fill in when the data arrives; no Lua error.
- `ActionButtonUseKeyDown` on or off: both work.
- Mouse click on the macro slot: same as a controller tap (stick centered → open/close only).
- `/cc ring Food add ...` (any valid ID other than `1`): refused with the "only ring 1"
  message; nothing saved.
- `/cc ring 1 add ...`, `/cc ring add ...` and `/cc ring 1 ADD ...` all act on ring `1`.
- Invalid IDs (`/cc ring Food! list`, `/cc ring Breakfast list` with 9 characters, non-ASCII
  letters): error naming the rules (1–8 letters or digits, no spaces); nothing saved.
- `/cc ring Food Yum add bread`: not read as the ID `Food Yum`; prints the ring usage with the
  no-spaces note; nothing saved.
- `/cc` owned by something else: `/couchcraft` still works; no error.
- A Blizzard API named here missing on Forever: rings turn themselves off with one chat
  message, no Lua errors, other Couchcraft features unaffected.

## Out of scope
- Hold-and-release from a key binding (may come back with the deferred custom-bindings idea).
- Adding/removing/reordering entries with the controller (part 2), a `move` slash command.
- Creating, renaming or deleting rings, or using any ring ID other than `1`; bumper paging
  between rings (part 3).
- Macros, mounts, toys, equipment sets or pets as ring entries.
- More than 8 slices.
- Using Blizzard's Start-button wheel or adding pages to it.
- Picking a target unit for the item/spell beyond what the game does by default.

## Acceptance criteria
- [ ] AC1: `/cc ring macro` creates (or reuses) an account macro named `CC Ring 1` and
  puts it on the cursor; with no free account macro slot it prints why and does nothing else.
  *(unit + manual)*
- [ ] AC2: With the macro on an action bar slot and 1–8 entries, a first tap opens the ring
  with that many evenly spaced slices, first at the top, clockwise. *(manual + unit for layout)*
- [ ] AC3: Moving the right stick highlights the slice it points at and shows its name in the
  center; centered stick highlights nothing. *(manual)*
- [ ] AC4: Second tap with a slice highlighted uses that item or casts that spell and closes the
  ring; with the stick centered it closes and uses nothing. *(manual)*
- [ ] AC5: AC4 also works **in combat** (e.g. a healing potion and an instant spell), with no
  "Interface action failed", no `ADDON_ACTION_BLOCKED`, no Lua errors. *(manual)*
- [ ] AC6: B closes the open ring without using anything, in and out of combat; afterwards B
  does its normal job again. *(manual)*
- [ ] AC7: Angle → slice: for N = 1..8, given stick x/y, returns the right slice (boundaries,
  top = 1, clockwise) and "none" inside the dead zone. The snippet's math comes from the same
  source as the highlight's. *(unit + static)*
- [ ] AC8: Slices show icon, item count and cooldown, and grey out when the item count is 0,
  the spell is unknown/unusable, or it's on cooldown. *(manual + unit for the grey decision)*
- [ ] AC9: `ring add` accepts item links, spell links, item IDs and names (bag items first, then
  known spells); refuses duplicates, a 9th entry, unknown names and combat, each with a
  message. `remove <slice>`, `list`, `clear` behave as described; `list` works in combat.
  *(unit)*
- [ ] AC10: Contents save per character in the `CouchcraftCharDB.rings.list` record with
  `id = "1"` and survive `/reload` and relog; malformed saved entries and invalid or duplicate
  ring records are ignored without errors; valid rings other than `1` are left untouched.
  *(unit + manual)*
- [ ] AC11: Out of combat, opening a game window, dying, entering a vehicle or a cinematic closes
  the ring. In combat, death/vehicle/pet battle close it via the state driver; anything else
  pending closes at `PLAYER_REGEN_ENABLED`. *(manual)*
- [ ] AC12: The settings checkbox "Controller item rings" exists, defaults on, and when off
  taps do nothing. *(unit + manual)*
- [ ] AC13: Works with `ActionButtonUseKeyDown` both on and off. *(manual)*
- [ ] AC14: No taint: after using the ring in combat, other action bar slots, Blizzard's
  Start-button wheel, bag item use and the bumper tab switching (spec 004) all still work, with
  no blocked actions or Lua errors. *(manual)*
- [ ] AC15: Couchcraft never calls `GamepadMode` binding-group functions, never touches
  `GamepadRadial`, and copies no Blizzard code. *(static + review)*
- [ ] AC16: Empty ring: a tap prints "Ring 1 is empty…" and opens nothing. *(unit + manual)*
- [ ] AC17: Camera: record whether the right stick still turns the camera while the ring is
  open. Either result passes (user decision); the result goes in the test plan and CLAUDE.md's
  "Confirmed in game". *(manual)*
- [ ] AC18: **Multi-ring ready:** ring code is instance-based and keyed by ring ID; frame,
  button, macro and message names come from the patterns in "Built for many rings"; a unit test
  creates a second ring instance with an alphanumeric ID (e.g. `Food`) in the stubs with its
  own entries and shows its attributes, names and saved data don't collide with ring `1`'s,
  and that opening one closes the other. No player-facing way to create it yet.
  *(unit + static)*
- [ ] AC19: `/cc` and `/couchcraft` both run every Couchcraft command (`help`, `settings`,
  `version`, `ring …`); `/cc help` lists commands as `/cc …` and notes `/couchcraft` works too.
  *(unit + manual)*
- [ ] AC23: Ring IDs: `/cc ring add …`, `/cc ring 1 add …` and `/cc ring 1 ADD …` act on ring
  `1`; `/cc ring Food list` (valid ID, not `1`) gives "Only ring 1 is available for now.";
  the ID validator rejects any string containing a space (e.g. `"Food Yum"`, `" Food"`) as well
  as symbols, non-ASCII letters or more than 8 characters; `/cc ring Food Yum add bread` is never
  treated as ring `Food Yum` and saves nothing. Invalid IDs get the ID-rules
  error; reserved subcommand names are never read as IDs; ID matching is case-insensitive.
  Nothing is saved on any refusal. *(unit)*
- [ ] AC20: No leftover "wheel" naming in Couchcraft's code, frame names, saved data or
  player text (except references to Blizzard's Start-button wheel). *(static)*
- [ ] AC21: The release step bumps the TOC to 0.6.0 and adds a CHANGELOG entry; TOC and
  CHANGELOG agree. *(automated)*
- [ ] AC22: luacheck is clean and busted passes with the Blizzard export, 0 pending.
  *(automated)*

## Open questions
(To verify in game or in the export during the tasks; none block planning.)
- Exact shape of `GetGamePadState()` / `C_GamePad.GetDeviceMappedState()` stick data on Forever:
  are `x`/`y` present besides `len`, and is the right stick always the same index? Is
  `C_GamePad.StickIndexToConfigName` reachable from the restricted environment?
- Does a protected frame with `EnableGamePadStick(true)` stop the right stick from turning the
  camera on Forever?
- Does a `/click` from a macro on Blizzard's **gamepad** action bar (`GamepadMainActionBarFrame`,
  which sends both down and up clicks to the slot) run the macro once per tap with
  `ActionButtonUseKeyDown` both on and off?
- Can `SetBindingClick` from the snippet override `PAD2` while Blizzard's gamepad bindings are
  active (spec 004 showed `SetOverrideBindingClick` works on the bumpers out of combat)?
- Forever names and limits for the account macro APIs, including the macro name length
  (assumed 16 characters; if it's shorter, shorten the `CC Ring` prefix or the ID limit, not
  the ID rules' character set).
- Is `/cc` free on Forever? Blizzard's slash strings are localized globals that aren't in the
  code export, so check in game (`/dump SLASH_...` or just try `/cc help`) with no other addons
  loaded.

## Decisions made during planning (user-confirmed 2026-11-26)
- A missing macro API (`CreateMacro` etc.) only disables `/cc ring macro`; rings keep working,
  so a hand-made `/click CouchcraftRing1` macro still works. Any other missing API named here
  still turns rings off. (Tasks file, decision 12.)
- The global cooldown doesn't grey a slice; only real cooldowns do. (Decision 11.)
- `/cc ring add <name>` for an uncached item asks the player to retry instead of waiting.
  (Decision 10.)
- Secret cooldowns: the cooldown widget refuses secret values from addon code
  (`SetCooldown` is `SecretArguments = "AllowedWhenUntainted"` in the export). When a slice's
  cooldown is secret, its swipe is cleared and the slice isn't greyed. The in-game test checks
  whether cooldowns are actually secret; Blizzard's duration-object API is a possible later fix.
  (T6, user decision 2026-11-26.)
