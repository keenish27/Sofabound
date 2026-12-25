# Tasks for 044: Combat cooldowns, turning forms off, and mounting from a form
Spec: docs/specs/044-combat-cooldowns-and-forms.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Show spell cooldowns in combat | none | yes | no | done |
| T2 | Turn Stealth and forms off, and mount from a form | T1 | yes | no | done |
| T3 | Update the docs and What's New, and set version 0.12.2 | T2 | no | no | todo |

T1 and T2 don't share code. They run in this order because both edit `tests/wow_stubs.lua`. UI is `no` everywhere: the spec has no design work.

## Shared decisions
### Which abilities, by class
Names come from `C_Spell.GetSpellName`. All ranks of a spell share one name in this client (export: `SpellFlyout.lua:305-344` groups ranks by
name), so a slice of any rank matches by comparing names, and `/cast <name>` without a rank casts the highest known rank. Only the player's own
class (`UnitClass("player")`, 2nd return) is looked at. Any other class, and any other spell, keeps `type = "spell"` with the saved ID.

| Class | Ability | Found by | On when | Off with |
|---|---|---|---|---|
| ROGUE | Stealth | name of 1784 | `[form]` | `/cancelaura <name>` |
| SHAMAN | Ghost Wolf | name of 2645 | `[form]` | `/cancelaura <name>` |
| PRIEST | Shadowform | name of 15473 | `[form]` | `/cancelaura <name>` |
| DRUID | Prowl | name of 5215 | `[stealth]` | `/cancelaura <name>` |
| DRUID | every form | the known forms, see below | `[form:N]` | `/cancelform` |

- **Druid forms need no ID list.** For each `i` up to `GetNumShapeshiftForms()`, the 4th return of `GetShapeshiftFormInfo(i)` is its spell ID (export:
  `StanceBar.lua`, `UpdateState`). A slice whose name equals that spell's name is form number `i`. A form the druid doesn't know isn't there, so its slice stays a plain spell.
- **Bear Form (5487) and Dire Bear Form (9634)** have different names but act as ranks (export: `SpellFlyout.lua:321-323`). A Bear Form slice uses Dire Bear's
  number and name when Dire Bear is a known form, else Bear's. A Dire Bear slice never falls back to Bear.
- **Evidence for the IDs:** 5487 and 9634 are in code that Forever loads. 1784 and 2645 are only in Blizzard's shared and Mainline tutorial files. **5215 and 15473
  are nowhere in the export.** A wrong ID is harmless: nothing matches and the slice casts as today. The test plan's first step checks them.
- `[form]` covers Stealth, Ghost Wolf and Shadowform because the export lists all three as forms (`Blizzard_FrameXMLBase/Constants.lua:326-337`). It also keeps a night elf
  rogue's Stealth working from Shadowmeld, which `[stealth]` might not.

### The macro texts
Lines are joined with `\n`. The same text is used in and out of combat.
- Stealth, Ghost Wolf, Shadowform: `/cast [noform] <name>`, `/stopmacro [noform]`, `/cancelaura <name>`
- Prowl: `/cast [nostealth] <name>`, `/stopmacro [nostealth]`, `/cancelaura <name>`
- Druid form N: `/cast [noform:N] <name>`, `/stopmacro [noform:N]`, `/cancelform`
- Druid's mount pick: `/cancelform [form,nocombat]`
- Shaman's mount pick: `/cancelform [form,nocombat]`, then `/cancelaura [nocombat] <Ghost Wolf's name>`. Without the name yet, only the first line.

### Order inside one press
The secure action runs inside `OnClick`, and `PostClick` is a separate script that runs after it, on the same press (export: `SecureHandlers.lua`, `Wrapped_Click`). So the form is
left first and `SummonByID` comes after. Whether the server accepts both on one press is F1.

### Version
T3 sets the TOC to 0.12.2, so the separate release step is skipped. T1 and T2 leave the TOC version alone (T2 adds one file line).

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1-AC5 | T1 |
| AC6-AC10 | T2 |
| AC11, AC12 | verify step (test plan), then the in-game test |
| AC13 | T3 |
| AC14 | every task |

## Carry to test plan
- **First, any character of any class:** `/run for _,i in ipairs({1784,2645,15473,5215,5487,9634}) do print(i,C_Spell.GetSpellName(i)) end`, twice if a name is missing. Pass: Stealth, Ghost Wolf,
  Shadowform, Prowl, Bear Form, Dire Bear Form. A different name means that ability isn't fixed: correct its ID.
- **User, any character (AC11), `/reload` first:** C1, C2, C3, in both styles. For C3 also check a spell whose cooldown ends just after another cast. Then ordinary spell, item and mount slices, by flick and by A.
- **For the player who reported it (AC12), a separate short section in plain words:** T1, T2 and F1, by flick and by A. Also a slice holding a lower rank (it casts the highest, and note whether it looks greyed); a Bear
  Form slice once Dire Bear is known; Prowl; another form's slice while in a form; a mount picked in combat while in a form (the form stays). Shadowform needs a priest, who should also mount in Shadowform.
- From T1: in the C1 test, watch for "Interface action failed" too, because a `pcall` can't hide a blocked action.
- From T2, optional for a night elf druid: use the Prowl slice while in Shadowmeld, and note what happens. It may do nothing.
- Record the results in the spec, and what other specs need in `docs/client-facts.md`.

## Gaps
None block the work. C1-C3, T1, T2 and F1 are accepted untested (user, 2026-12-25). These were settled with the option closest to the spec, under the
user's standing answer, and are for the coordinator to log:
- **G1, spell IDs 5215 and 15473 aren't in the export:** use them and check them in game first (above).
- **G2, no event is certain to fire when a cooldown ends:** an open ring checks for it every 0.2 s (T1).
- **G3, a lower-rank slice may look greyed** if the game says that rank isn't known any more. Unchanged from today; only noted in the test.
- **G4, What's New holds one release's notes:** the 0.12.2 notes replace the 0.12.1 ones, as 0.12.1's replaced 0.12.0's. Someone who skips 0.12.1 finds those in the CHANGELOG and README.

## Questions for the user
none
