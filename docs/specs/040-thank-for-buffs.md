# 040: Thank players who buff you

Status: Built
Client: WoW Forever, Interface 16001
Version bump: none (0.12.0 → 0.12.0). Joins the unreleased 0.12.0 (user decision, 2026-12-23)
Major UI change: yes (a new Settings category with one select)

## Goal
When another player gives you a long buff, your character thanks them without you having to target them or open the emote list.

## User stories
- As a controller player, I thank people who buff me without stopping to find them and pick an emote.
- As any player, I choose who gets thanked, or turn it off.

## Behavior
1. When another player gives you a long buff out of combat, your character does Blizzard's `/thank` emote at them. Chat shows
   Blizzard's own line for it.
2. A setting, **Thank Players for Buffs**, on a new **Social** page in Settings, says who is thanked. It applies at once (choices: user decision, 2026-12-23):

   | Choice | Who is thanked |
   |---|---|
   | Off (default) | Nobody |
   | Everyone | Any player |
   | My Group | Players in your party or raid |
   | Not in My Group | Players in neither your party nor your raid |

3. Only buffs that last 5 minutes or more when cast count, so short heals and shields don't (user decision, 2026-12-23). Buffs
   with no time limit, such as auras, don't count.
4. The same player is thanked at most once every 5 minutes, however many buffs they cast (user decision, 2026-12-23).
5. A player renewing a buff you already have counts as a new buff.
6. Buffs you get in combat are never thanked, not even after combat (user decision, 2026-12-23).
7. Your own buffs, and buffs from pets, NPCs, items and objects, are never thanked.
8. Buffs you already have when you log in, reload or go through a loading screen aren't thanked.
9. If the client won't say who cast the buff, nothing happens. Sofabound never guesses, and never thanks your current target instead.

## Design
From the ui-designer (2026-12-23); the Social page is the user's choice from its comparison (2026-12-23). One new category and one
select row in the Sofabound Settings window. Everything not listed here is as spec 038 has it: art, fallbacks, sounds, focus
look, footers, Defaults and mouse.

### Place
A fourth category, **Social**, after Auction House, with one row. Blizzard's own Options has a category of that name for settings
about other players (`SOCIAL_LABEL`).

| Page | # | Label | Control | Default | Child of | Saved in `SofaboundDB` |
|---|---|---|---|---|---|---|
| Social | 1 | Thank Players for Buffs | select: Off, Everyone, My Group, Not in My Group | Off | | `buffThanks.who` |

### Wording
Plain English in `SettingsData.lua`, like the window's other rows. Tooltip description (" / " is a line break, bold is white, the
rest is gold):

> Your character uses the /thank emote when another player gives you a buff that lasts 5 minutes or more. / **My Group:** players in
> your party or raid. / **Not in My Group:** all other players. / Each player is thanked at most once every 5 minutes. Buffs you get
> in combat are skipped.

### Controller and states
- As every select row: Left/Right steps the choice, A opens the list, B goes back to the category list. Nothing wraps, so Social
  is now the last page for Down and RB.
- Each choice applies as soon as it's shown, including ones passed while stepping. Changing it never emotes by itself.
- The row has no master, so it's never greyed.
- If an API the feature needs is missing, the row is left out, and the empty Social category with it (spec 038's rule).
- Nothing is shown when a thank-you is skipped or refused: no red text, sound or chat line.

## Data & SavedVariables
- `SofaboundDB.buffThanks.who`: `"off"`, `"everyone"`, `"group"` or `"notGroup"`. Default `"off"`, merged into existing saves.
- Who was thanked, and when, is kept in memory only and forgotten on reload.

## Events / APIs involved
From the export; see P1-P4 for what's unproven.
- `UNIT_AURA` for `player`: `addedAuras`, `updatedAuraInstanceIDs`, `isFullUpdate`.
- `C_UnitAuras.GetAuraDataByAuraInstanceID`, `C_UnitAuras.GetAuraCasterGUID`, `GetPlayerInfoByGUID`.
- `UnitTokenFromGUID` with `UnitInParty` / `UnitInRaid`, or the group's own GUIDs, to tell who is in the group.
- `C_ChatInfo.PerformEmote("THANK", name)`.

## Combat & taint considerations
- Blizzard's docs say aura data is secret during combat, boss encounters, challenge modes and PvP matches. Nothing is read in
  combat, and every value is checked with `issecretvalue` before it's compared or used as a table key.
- No secure frames, bindings or Blizzard frames are touched.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| P1: an addon can emote with no button press | `PerformEmote` is marked `HasRestrictions`; spec 030 only proved it from a click | `/sbthank timer`, then touch nothing for 5 seconds. Pass: your character thanks, with no blocked-action message | risk accepted by the user (2026-12-23); passed in normal play (2026-12-27) |
| P2: the caster of a buff from a **group member** can be read, and the emote names them | `GetAuraCasterGUID` was never used in game | A group member casts a long buff on you. Pass: the probe prints their name, and chat says you thank **them** | risk accepted by the user (2026-12-23); passed in normal play (2026-12-27) |
| P3: the same for a **stranger** you haven't targeted | The client may hide casters it has no unit for. Everyone and Not in My Group need this | A player outside your group buffs you while you target nothing. Pass: as P2 | risk accepted by the user (2026-12-23); worked outside the group in normal play (2026-12-27), target not reported |
| P4: with someone else targeted, the emote still goes to the caster | An unknown name may fall back to the target | Repeat P2 or P3 with another player or an NPC targeted. Pass: chat names the caster, not the target | risk accepted by the user (2026-12-23), untested |
| P5: renewing a buff can be told apart | It may arrive as an update or as a new buff | The same player casts the same buff again. Pass: the probe prints "renewed" or "new" | risk accepted by the user (2026-12-23), untested |
| P6: loading screens and combat are quiet | Buffs may be reported again after a loading screen; combat values are secret | With a long buff on, `/reload` and use a portal or boat; then fight something. Pass: no thank-you and no Lua error | risk accepted by the user (2026-12-23); quiet in combat in normal play (2026-12-27, user about 90% sure), loading screens not reported |

The user has no reliable way to get buffed on demand, so they'll use the finished feature in normal play and report anything that goes
wrong (2026-12-23). P4-P6 aren't confirmed client behavior: don't add them to `docs/client-facts.md` until they're seen.

If P1 fails, the feature can't be automatic: drop it, or make it a "thank the last player who buffed me" ring slice. If only P3
fails, keep Off and My Group.

## Addon communication
None. The emote is an ordinary public one.

## Edge cases
- Several players buff you at once: each is thanked once.
- One cast that buffs the whole group counts like any other buff.
- The caster has walked out of range: Blizzard decides what the emote does.
- The caster joins or leaves your group: what counts is the group at the moment of the buff.
- Blizzard refuses the emote (for example while dead): nothing is shown, and it isn't tried again.
- An API is missing: the row and the Social page are hidden, and nothing runs.

## Out of scope
- Other emotes, whispers or chat messages.
- Thanking for heals, resurrections, summons, trades or portals.
- Thanking for buffs received in combat.
- Per-buff or per-player lists.

## Acceptance criteria
- [ ] AC1: With Everyone, a player's 5-minute-or-longer buff out of combat calls `PerformEmote("THANK", <caster>)` once.
- [ ] AC2: Off never emotes, and is the default for new and existing saves.
- [ ] AC3: My Group thanks only party and raid members; Not in My Group thanks only players in neither.
- [ ] AC4: Buffs shorter than 5 minutes, or with no time limit, aren't thanked.
- [ ] AC5: A second buff from the same player within 5 minutes isn't thanked; one after 5 minutes is. Different players are separate.
- [ ] AC6: A renewed buff counts as a new one; other changes to a buff you already have don't.
- [ ] AC7: Your own buffs, and buffs from casters that aren't players, aren't thanked.
- [ ] AC8: Nothing is thanked in combat, or afterwards for a buff received in combat.
- [ ] AC9: Full updates (login, reload, loading screens) thank nobody.
- [ ] AC10: A secret or missing caster, duration or name does nothing and raises no error.
- [ ] AC11: Changing the setting applies at once, and Defaults puts it back to Off.
- [ ] AC12: Settings has a fourth page, Social, after Auction House, with the row, choices and description in Design. Without the
  needed APIs, the page isn't there.
- [ ] AC13 (in game): the emote reaches the caster while something else is targeted, with no blocked-action message or Lua error.

## Open questions
None.
