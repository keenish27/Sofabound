# 044: Combat cooldowns, turning forms off, and mounting from a form

Status: Built
Client: WoW Forever, Interface 16001
Version bump: patch (0.12.1 → 0.12.2) (user decision, 2026-12-25)
Major UI change: no (slices keep their look; the existing swipe and grey now also work in combat)

**Build only after specs 042 and 043 are merged to `main`,** on `spec/044-combat-cooldowns-and-forms` made from `main`.
It relies on 043: a slice is only ever used by a flick or by A, never by a second tap. Check this spec against the
merged code before planning.

## Goal
Ring slices behave like action bar buttons in three places where a player reported they don't: cooldowns in combat,
turning Stealth and forms off, and mounting while in a form.

## User stories
- As a player in combat, I open a ring and see which spells are on cooldown.
- As a rogue, druid, shaman or priest, I use my Stealth or form slice again and it turns off.
- As a druid or shaman in a form, I pick a mount and end up mounted, without leaving the form myself first.

## Behavior
### Cooldowns in combat
1. A spell slice shows its cooldown swipe in combat, in rings and flyouts, as it does out of combat.
2. It's greyed in combat while its own cooldown runs. The global cooldown alone never greys it, as today.
3. If the game doesn't say whether it's the spell's own cooldown or the global one, the slice isn't greyed.
4. When a cooldown ends while the ring is open, the swipe and the grey go away.
5. Items, toys and pets keep today's code. If the game hides their times, they show no swipe, as today.

### Turning Stealth and forms off
6. Using the slice of an ability in this list turns it **on** when it's off, and **off** when it's on, in and out of
   combat: rogue Stealth, every druid form, druid Prowl, shaman Ghost Wolf, priest Shadowform.
7. Using a different form's slice while in a form does what the game does for that cast. Only the slice of the form
   you're in turns it off.
8. Turning one on casts the highest rank the character knows, even if the slice holds a lower rank.
9. Every other spell slice is cast exactly as today, warrior stances included.

### Mounting from a form
10. For druids and shamans, out of combat, picking a mount slice first leaves the form, then summons the mount, on the
    same press. With no form on, it only summons.
11. In combat, a mount slice never takes you out of a form. It still only dismounts, as today.
12. Other classes' mount slices are unchanged. Picking a mount never cancels Stealth or Shadowform: a priest can mount
    in Shadowform (user decision, 2026-12-25).

## Design
None: existing swipe and greyed look.

## Data & SavedVariables
None. Saved slices keep their kind and ID, so existing Stealth, form and mount slices are fixed without being re-added.

## Events / APIs involved
**Cooldowns** (export: `SpellDocumentation.lua`, `SpellSharedDocumentation.lua`, `FrameAPICooldownDocumentation.lua`)
- `C_Spell.GetSpellCooldown` can return secret `startTime` and `duration` in combat. `isEnabled`, `isActive` and
  `isOnGCD` are marked `NeverSecret`. The export says to trust `isOnGCD` only while handling `SPELL_UPDATE_COOLDOWN`.
- When the times are secret: `C_Spell.GetSpellCooldownDuration(id)` returns a duration object, handed unread to
  `Cooldown:SetCooldownFromDurationObject`.
- `RingDisplay.ReadCooldown` is where the times are dropped today.
- `C_Item.GetItemCooldown` isn't marked as returning secrets.

**Forms and mounts**
- Secure action `type = "macro"` with `macrotext`, on the flick buttons and 043's A button.
- Macro commands `/cast`, `/stopmacro`, `/cancelform`, `/cancelaura`, with `[form]`, `[stealth]` and `[combat]` conditions.
- `GetNumShapeshiftForms` and `GetShapeshiftFormInfo` for form numbers, and `UPDATE_SHAPESHIFT_FORMS` when they change.
- `C_MountJournal.SummonByID` from PostClick, as today.

## Combat & taint considerations
- Secret values are never compared, calculated with or stored in saved data.
- The macro text is built and written out of combat only. A form learned in combat applies when combat ends.
- **Cast before cancel.** The text casts if the form is off, stops there, and only then cancels. A cancel takes effect
  at once, so a cast after it puts the form straight back on.
- **How each one comes off:** druid forms with `/cancelform`; Stealth, Prowl, Ghost Wolf and Shadowform with
  `/cancelaura` and the name. Prowl isn't a form to the game, so it's checked with `[stealth]`.
- **Mounts:** the secure action leaves the form (nothing in combat), and PostClick summons after it. For shamans it uses
  both `/cancelform` and `/cancelaura`, because the reference addons disagree on which one ends Ghost Wolf.
- `CancelShapeshiftForm` is protected: never call it, or any cast or cancel function, from addon code.
- Every use clears `macro` and `macrotext` first, so nothing leaks into the next slice.
- Spell names come from the game, never from saved data, so the text can't carry anything a player or file put in.

## Unproven client behavior
C1-C3, T1, T2 and F1 were accepted untested by the user on 2026-12-25 ("Accept all, test at the end"). G1 and G2 came up
in planning and were accepted under the user's standing answer for this run.

| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| C1: an addon can hand a spell's duration object to its own cooldown frame in combat | Both reference addons do it; not seen by the user | In combat, use a spell with a cooldown over 5 seconds, then open its ring. Pass: the swipe shows, no Lua error | risk accepted by the user (2026-12-25); passed in game (2026-12-26) |
| C2: `isActive` and `isOnGCD` can be read in combat, and are right when the ring opens | The export warns about `isOnGCD` outside its event | Same test. Pass: that slice is greyed and slices only on the global cooldown aren't | risk accepted by the user (2026-12-25); passed in game (2026-12-26) |
| C3: the slice refreshes when the cooldown ends | No event may fire at that moment | Keep the ring open until it ends. Pass: swipe and grey go | risk accepted by the user (2026-12-25); passed in game (2026-12-26) |
| T1: `macrotext` runs from the flick buttons and the A button | Rests on 042's M1, M2 and 043's N2 | Use a Stealth, form, Ghost Wolf or Shadowform slice with each. Pass: it casts, no "Interface action failed" | risk accepted by the user (2026-12-25) |
| T2: the second use turns it off, in and out of combat | ControllerForever says this works; the user has no such character | Use the slice twice. Pass: on, then off, and it stays off | risk accepted by the user (2026-12-25) |
| F1: leaving the form and `SummonByID` work on one press | ControllerCompanion does this, with no in-game result noted | In a form, outdoors, pick a mount. Pass: one press mounts. Partial: only the form drops | risk accepted by the user (2026-12-25) |
| G1: 1784, 2645, 15473 and 5215 are the spell IDs of Stealth, Ghost Wolf, Shadowform and Prowl | The last two are nowhere in the export. A wrong ID is harmless: that slice casts as today | Print the names of the IDs on any character. Pass: the right names | risk accepted under the user's standing answer (2026-12-25); passed in game (2026-12-26) |
| G2: an open ring can ask for a spell's cooldown every 0.2 s in combat, and `isActive` turns false when it ends | No event is certain to fire at that moment (C3) | Same test as C3 | risk accepted under the user's standing answer (2026-12-25); passed in game (2026-12-26) |

**If F1 is only partial,** the summon came too soon. Change the design then, with the user.

### Reference addon findings (read 2026-12-25; ideas only, no code copied)
- **ControllerForever 4.1:** its notes describe the reported bug, seen in game: Bear Form pressed in Bear dropped the form
  and put the aura straight back, and Stealth pressed while stealthed didn't come off. A player reported the same for
  Ghost Wolf. Its fix is the cast, stop, cancel order above (`forms.basePress`, `forms.shamanPress`).
- It reads `isActive` and `isOnGCD` in fights (`ControllerForever_ProcAlerts.lua`) and falls back to the duration object
  (`updateCooldownFrame` in `ControllerForever_RuleBar.lua`).
- **ControllerCompanion 2.1.0:** its notes say the game leaves a form by itself when Blizzard's journal or action buttons
  summon, but not when addon code does. For druids and shamans it runs `/cancelform [form]`, then `SummonByID` from
  PostClick (`ns.WheelSliceAction`, `ns.UseWheelMount`). It uses the duration object too (`SpellSwipe`).
- **ControllerPlus:** no cooldown display and no form handling.

## Addon communication
None.

## Edge cases
- Learning a new form changes the form numbers: the slices are rebuilt, after combat if needed.
- A form the character doesn't know: greyed and does nothing, as today.
- A form's name not loaded yet: that slice casts as today until the name is available.
- Leaving a form for a mount that then can't be summoned (indoors, for example): the form is still lost. Accepted.
- A macro slice (042) that casts a form isn't changed: it does what the player wrote.
- Other languages: names come from the game, so nothing is matched against English text.

## Out of scope
- Leaving Shadowform to mount: it doesn't stop you mounting.
- Paladin auras, hunter aspects and other toggles.
- Lighting up the slice of the form you're in.
- Countdown numbers on slices, and cooldowns on macro slices.

## Acceptance criteria
- [ ] AC1: With secret times and an active cooldown, a spell slice's cooldown frame gets the duration object, in both
  displays, and no secret is compared or calculated with (unit tests).
- [ ] AC2: With secret times, a slice is greyed only when `isActive` is true and `isOnGCD` is false; with `isOnGCD` true or
  missing it isn't (unit tests).
- [ ] AC3: If the duration API or method is missing, fails or returns nothing, the swipe is cleared with no error (unit tests).
- [ ] AC4: With readable times, and for items, toys and pets, the display is as before (existing and new unit tests).
- [ ] AC5: A slice open when its cooldown ends loses the swipe and the grey (unit test; in-game check).
- [ ] AC6: Each ability in Behavior 6 gets a text that casts when off, stops, then cancels its own way, on flick and on A
  (unit tests per ability).
- [ ] AC7: Warrior stances and all other spells still use `type = "spell"` with the saved ID (unit tests).
- [ ] AC8: A change in the known forms rebuilds the texts; in combat that waits until combat ends. No change writes
  nothing and leaves an open ring open (unit tests).
- [ ] AC9: A druid's or shaman's mount pick sets the leave-form action, conditioned on not being in combat, and PostClick
  then summons. Other classes, priests in Shadowform included, set no secure action (unit tests).
- [ ] AC10: After any of these, using another kind of slice leaves no `macrotext` behind (unit tests).
- [ ] AC11: In game, the user checks C1-C3 on any character, and that ordinary spell and mount slices still work, with no
  "Interface action failed", blocked-action popup or Lua error (`/reload` first).
- [ ] AC12: The in-game test plan has a separate short section, in plain words, for the player who reported these: T1, T2
  and F1. Shadowform's T1 and T2 need a priest player. Until someone answers, those steps are marked untested, not passed. They don't hold up the release.
- [ ] AC13: CHANGELOG, README and What's New cover the three fixes for 0.12.2, and the TOC says 0.12.2.
- [ ] AC14: `.claude/scripts/check.sh` passes with 0 pending.

## Open questions
None.
