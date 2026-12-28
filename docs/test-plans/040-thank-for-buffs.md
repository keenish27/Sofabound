# Test plan 040: Thank players who buff you

Spec: docs/specs/040-thank-for-buffs.md (texts and states: see its Design)
Tasks: docs/tasks/040-thank-for-buffs.md
Branch: spec/040-thank-for-buffs
Client: WoW Forever, Interface 16001. Release under test: 0.12.0

Automated: AC1-AC12 are covered (`.claude/scripts/check.sh`), as far as stubs can show. AC13 and P1-P6 can't be.

**Two separate parts.** Sections A and B can be done now and are a complete test run. "In normal play" waits for
someone to buff you: nothing in it holds up A and B. You accepted P1-P6 as untested on 2026-12-23.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- "Interface action failed" shows once per load: **`/reload` before each step marked (reload)**.

## Install

Only when you ask for it. Delete the installed `Sofabound/` folder (and any older copy under a former name) from
`/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Do not copy over
it. Log in and `/reload`: Sofabound shows 0.12.0. An earlier 0.12.0 build has no Social page, so seeing it confirms
the new one.

## A. Quiet on its own (do first; AC2, AC11)

- **A1 (reload)** `/sofa settings`, RB to **Social**: the setting is **Off**.
- **A2 (reload)** Step Left/Right through **Everyone, My Group, Not in My Group** and back to Off. Then choose Everyone.
  No emote, chat line, red text or error at any point. It doesn't wrap past Off or Not in My Group.
- **A3** With Everyone on, `/reload`, then use a portal, boat or other loading screen: the choice is kept, no emote or
  error.
- **A4** Still on Everyone, fight something, and cast any buff of your own out of combat and in it: no emote, no error,
  abilities and jump work as before.

## B. The Social page (AC11, AC12)

- **B1** **Social** is the fourth category, after Auction House, with one row. RB and Down stop there; nothing wraps.
  A or Right enters the row, B returns to the category list.
- **B2** The label "Thank Players for Buffs" and the value "Not in My Group" show in full. A opens the list: all four
  rows show in full, A chooses, B cancels and leaves the old choice.
- **B3** The description is fully on screen, with "My Group:" and "Not in My Group:" in white, and it hides while the
  list is open.
- **B4** RB/LB back and forth between Social and Rings, then click between them with the mouse: the first row is always
  that page's own control, with nothing left over from the other.
- **B5** Set a choice on Social and change something on another page. Up to **Defaults**, A, then **X** (These
  Settings): Social goes back to Off and the other page keeps your change. Set a choice again, open Defaults on
  another page and press X: Social is unchanged.
- **B6** With the mouse, the row's arrows step and a click opens the list.
- **B7** Turn Gamepad UI off (reloads): Social is there, and the list opens by click and works. Turn it back on.

Leave the setting on **Everyone** when you're done, for the part below.

## In normal play (P1-P6, AC13)

Not a test session: play as usual and report what you see, whenever it happens. A buff counts if another player casts
it on you **out of combat** and it lasts **5 minutes or more**.

Expected: your character thanks **that player** by itself, and chat shows the usual `/thank` line naming them.

| Watch for | What should happen | Check |
|---|---|---|
| Any counting buff | The emote happens with no button press, popup or error | P1 |
| Buff from a group or raid member | Chat names them | P2 |
| Buff from a stranger you haven't targeted | Chat names them | P3 |
| Buff while you have someone or something else targeted | Chat names the caster, **not** your target | P4, AC13 |
| Same player buffs again | Within 5 minutes of your thanks: nothing. After: thanked again, also for a renewal | P5 |
| Loading screen or `/reload` with their buff still on | No thank-you, no error | P6 |
| Buff received in combat | Nothing, then or after the fight | P6 |

Also try, if it comes up: **My Group** thanks only party or raid members (in a raid too), **Not in My Group** only
others. A pet's, NPC's or object's buff is never thanked.

**Report:** which row, the choice you had set, whether the caster was in your group or raid, what you had targeted,
whether you were moving, mounted or in a fight, what chat said, and any error text. Leave names out. A counting buff
with **nothing** happening is worth reporting too, and so is a thank-you that shouldn't have happened.

If something goes wrong, set the choice to **Off** and carry on. What it would mean:

- P1 fails (blocked, or no emote at all): the feature can't be automatic and the design has to change.
- Only strangers fail (P3): the choices that include strangers go, keeping Off and My Group.
- Your target gets thanked (P4): serious, report it at once. README's "whoever you have targeted" is then wrong too.

## Results

**2026-12-23: not tested, accepted by the user.** They have no solid way to test this, so there's no test session. They'll try the
settings as they play, and act on what they see or on bug reports.

| Steps | Result |
|---|---|
| A1-A4, B1-B7 | U, risk accepted by the user (2026-12-23) |
| P1-P6, AC13 | U, risk accepted by the user (2026-12-23) |

### 2026-12-27, seen in normal play (version, setting and target not reported)
- **P1** **P**: the automatic thanks worked.
- **P2** **P**: it worked for players in the user's group.
- **P3** **P** for players outside the group. Whether they were targeted wasn't reported.
- **P4**, **P5**, **P6**, **A1-A4**, **B1-B7** **U**: not reported.
- **Combat, unconfirmed:** the user thinks, about 90% sure, that it also worked in combat. AC8 says it shouldn't, and
  `BuffThanks.lua` returns early in combat and skips those buffs afterwards. A buff just before or after a fight, or a caster
  who was the one fighting, would look the same. Watch for it: a thank-you while the user is in combat is a fail of P6.
