# Test plan 044: Combat cooldowns, turning forms off, and mounting from a form

Spec: [044](../specs/044-combat-cooldowns-and-forms.md). Client: WoW Forever, Interface 16001. Release under test: 0.12.2.

Two parts. **Part A** is yours, on any character (about 20 minutes). **Part B** is a message for the player who
reported the problems. Its steps stay **untested** until someone answers, and they don't hold up the release.
Nothing in this plan has been seen working in game yet.

Mark each step **P**, **F** or **U** (not tried, say why). Never P for something you didn't see.

# Part A: your test

Install only when you ask for it, **with the game closed**: delete `Sofabound/` (and any copy under a former name)
from `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Never
copy over it.

**In every step, a Lua error, "Interface action failed" or a blocked-action popup is a fail.** "Interface action
failed" shows only once per load, so `/reload` (out of combat) before each new try.

- **Ring** and **Flyout** are the two ring styles (the "Style" row in the ring editor).
- **By flick** (Use Slices With: Flick): tap, push the right stick, let go. **By A** (Press A): tap, push, let go,
  press A. It's on the Rings page of `/sofa settings`.

## A1. Setup and spell names

- **S1** Log in, type `/reload`, then `/console scriptErrors 1`.
- **G1** Run this (run it twice if a name is missing):

  `/run for _,i in ipairs({1784,2645,15473,5215,5487,9634}) do print(i,C_Spell.GetSpellName(i)) end`

  Pass: Stealth, Ghost Wolf, Shadowform, Prowl, Bear Form, Dire Bear Form, in that order. **A different or missing
  name is a fail:** that ability won't be fixed until its ID is corrected. Record what printed.

## A2. Cooldowns in combat (riskiest; do each in Ring and in Flyout)

Make a ring with two spells: **Long**, with its own cooldown of 5 seconds or more, and **Short**, with none. Start a
fight that lasts long enough (`/reload` before it).

- **C1** In combat, use Long, then open the ring. Pass: Long shows the cooldown swipe. Ring ___ Flyout ___
- **C2** Same look. Pass: Long is greyed; Short isn't. Then wait until Long is ready, use any spell with no cooldown
  and open the ring within a second: Short may show the brief swipe but **isn't greyed**. Ring ___ Flyout ___
- **C3 and G2** Use Long, open the ring and leave it open, touching nothing, until the cooldown ends. Pass: swipe
  and grey both go within about a second of it becoming ready. Ring ___ Flyout ___
- **C4** Use Long. About a second before it's ready, use another spell, then open the ring at once. Pass: within
  about 2 seconds of Long becoming ready, it has no swipe and no grey, with the ring still open. Fail: it stays
  greyed. Ring ___ Flyout ___
- **C5** Out of combat, repeat C1 to C3 once. Pass: the same as in combat, and as before 0.12.2.

## A3. Ordinary slices still work

Make a ring with an ordinary spell, a usable item (food will do) and a mount. Mark U for anything you don't have.

| Step | What to do | Pass | By flick | By A |
|---|---|---|---|---|
| **O1** | Use the spell, out of combat | it casts once, ring closes | | |
| **O2** | Use the spell, in combat | as O1 | | |
| **O3** | Use the item, out of combat | used once | | |
| **O4** | Pick the mount, outdoors, out of combat | one use of the slice mounts you | | |
| **O5** | Pick the mount you're riding | you dismount | | |
| **O6** | In combat, pick a mount while not riding | nothing is summoned, no error | | |

- **O7** Right after O1 (an item or spell used after a mount, and the other way round). Pass: each slice does only
  its own thing.

## A4. The 0.12.2 update

- **V1** At your first login, or with `/sofa new`: What's New shows "Version 0.12.2" and four notes ("Cooldowns in
  Combat", "Turn Stealth and Forms Off", "Mount From a Form", "Tell Me if It Doesn't Work"; the last was added after V1 passed),
  nothing cut off. Scroll down if it doesn't all fit. It opens by itself only once: after
  closing it, `/reload` doesn't bring it back.
- **V2** The AddOns list shows Sofabound 0.12.2.

## A5. Retest for F1: mounts in an open ring

Passed 2026-12-26 (see Results). Use a ring with a mount and a spell, outdoors, `/reload` first.

- **R1** In combat, open the ring and leave it open until combat ends. Pass: the mount is grey, then lights up within about a
  second of combat ending. Spell slices don't turn grey for no reason. Ring ___ Flyout ___
- **R2** Out of combat, open the ring and leave it open while an enemy attacks you. Pass: the mount turns grey within about a second,
  with no error. Ring ___ Flyout ___
- **R3** After R1, pick the mount. Pass: one use mounts you. Open the ring while riding: that mount isn't grey.

# Part B: message to send

Everything between the two lines is meant to be copied and sent as is.

---

**Can you try the Sofabound fixes for Stealth, forms and mounts?**

This version should fix them, but I don't have a character that can test it, so I'd really like to know whether it
works for you. If something doesn't, please leave a comment on Sofabound's CurseForge page:
https://www.curseforge.com/wow/addons/sofabound

You need Sofabound **0.12.2**. Type `/sofa new` and the window should say "Version 0.12.2". Then type
`/console scriptErrors 1` so errors show.

There are two ways to use a ring slice, and it's worth trying both. Pick one out of combat: type `/sofa settings`,
go to the Rings page, and change **Use Slices With**.
- **Flick:** tap the ring's button, push the right stick to the slice, let go.
- **Press A:** tap, push, let go, then press A.

Add your Stealth or form spell to a ring (`/sofa rings`), and a mount too if you're a druid or shaman.

**1. Turning it off (rogue Stealth, any druid form, Prowl, Ghost Wolf, Shadowform)**

| What to do | What should happen | Flick | Press A |
|---|---|---|---|
| a. Out of combat, use the slice | it turns on | | |
| b. Wait 2 seconds and use it again | it turns off and stays off | | |
| c. In combat, use the slice (not Stealth or Prowl) | it turns on | | |
| d. Still in combat, wait 2 seconds, use it again | it turns off and stays off | | |

**2. Mounting from a form (druid and shaman)**

| What to do | What should happen | Flick | Press A |
|---|---|---|---|
| e. Outdoors, out of combat, in a form or Ghost Wolf, pick a mount **once** | you end up mounted | | |

If you only drop the form and don't mount, please say so. That's useful to know.

**Please tell me:** your class, which form, Flick or Press A, which letters worked and which didn't, and the exact
words of any error, including "Interface action failed". If that message appears, type `/reload` before trying again,
because it only shows once.

**Extra, only if you feel like it**

| What to try | What should happen | What happened |
|---|---|---|
| f. Put a lower rank of Stealth or Prowl on a ring (drag it from the spellbook) | turns on and off, at your highest rank; say if the slice looks greyed | |
| g. A Bear Form slice after you've learned Dire Bear Form | Dire Bear turns on, then off | |
| h. Prowl, on and off | on, then off (you stay in Cat Form) | |
| i. In one form, use a different form's slice | the same as using that form from your action bar | |
| j. In combat, in a form, pick a mount | you stay in your form | |
| k. While Prowling, out of combat, pick a mount | you mount; say whether Prowl ended | |
| l. Night elf druid: while using Shadowmeld, use the Prowl slice | Prowl turns on. It may do nothing; please say | |
| m. Priest: in Shadowform, pick a mount | you mount and keep Shadowform | |

---

## For recording answers to Part B (not part of the message)

| Message step | Spec item | Criteria | Result (class, Flick / Press A) |
|---|---|---|---|
| a, c | T1 (the macro text casts) | AC6, AC12 | |
| b, d | T2 (second use turns it off) | AC6, AC12 | |
| e | F1 (leave the form and mount) | AC9, AC12 | |
| f | G3 (lower rank), Behavior 8 | AC6 | |
| g, h | T1, T2 | AC6 | |
| i | Behavior 7 | AC6 | |
| j | Behavior 11 | AC9 | |
| k, l | open questions from the build | none | |
| m | Behavior 12; Shadowform T1, T2 are a to d | AC9, AC12 | |

Part A covers AC1-AC5 (C1-C5), AC7 and AC11 (G1, C, O steps), AC10 (O7) and AC13 (V1, V2). Record **C1-C3, G1, G2**
(and later **T1, T2, F1**) in the spec's "Unproven client behavior" table, and what other specs need in
`docs/client-facts.md`. The CurseForge description is updated by hand at release.

## Results

### 2026-12-26, 0.12.2 (branch `spec/044-combat-cooldowns-and-forms`, build `1067b09`)
The user ran a shortened list. No step failed; one oddity was seen (F1).

- **Flyout, by flick:** G1, C1, C2, C3 and G2, O1, O2, O4 **P**.
- **Ring, by A:** C1, C2, C3, O1, O2, O4, O5, O6, O7 **P**. C5, O3, V1, V2 **P** (reported with this group).
- **C4** **U**: not reported.
- **Part B** **U**: no answers yet.
- **F1, seen by the user:** a mount slice was greyed in combat. When combat ended with the ring open, it stayed greyed until the
  ring was closed and opened again.

### 2026-12-26, retest of F1 (build `0a3d5b9`)
- **R1**, **R2**, **R3**, **C4** **P**. The ring style wasn't reported.
- **Part B** **U**: still no answers.
