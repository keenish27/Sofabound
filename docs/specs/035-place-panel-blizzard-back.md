# 035: Place panel: B keeps your changes, like Blizzard

Status: Approved
Client: WoW Forever, Interface 16001
Version bump: patch (0.10.0 → 0.10.1)
Major UI change: no (removes one footer prompt and one text line, and reuses the existing Back label)

## Goal
Placing a ring on the gamepad action bar ends the way Blizzard's own "Bind to Action Bar" window does: what
you've already placed stays placed.

## User stories
- As a controller player, I place a ring over a spell I no longer want, press B, and the ring stays.
- As a controller player, I pick a ring up from the bar, change my mind, press B, and it goes back.

## Behavior
This replaces spec 033's full undo: behavior 19 (B and X), 21, the Placing rows of its footer table, AC7 g and h, and
the "placing ends as Cancel" edge cases. The rest of spec 033's place flow is unchanged.

Blizzard has two cases, and Sofabound follows both. The first change to the bar decides which one applies, until
placing ends.

### Placing (the usual case)
Y on a ring, then a press on an empty slot or on one holding something other than this ring.
1. An empty slot takes the ring and placing ends, as today.
2. An occupied slot takes the ring, and its old action is held, as today. It can be placed on another slot, which can
   hand over the next action, and so on.
3. **B Back**, at any point: placing ends and the editor returns. Everything placed stays. **A held action is left
   off the bar**, with no message, as Blizzard does. With nothing held, nothing has changed.
4. **X is not offered.** With no trigger held it's an ordinary locked press and gives the locked refusal.

### Moving (the ring was picked up)
Y on a ring, then a first press on a slot that already holds this ring. The ring is picked up and held (Blizzard's edit mode).
5. It can be placed elsewhere, and an occupied slot hands over its action, as today.
6. **B Cancel**: the held thing goes on the slot the ring was first picked up from, and placing ends. Other changes
   stay. So if the ring now sits where a spell was, the spell goes to the ring's old slot: they swap.
7. **X Unbind**: works as in spec 033, with its chat lines and its two refusals (pet action, flyout 253).

### Every other ending
8. Escape, Alt-Z, combat starting, a loading screen, `/sofa rings`, and the ring or its macro being deleted or
   renamed: everything placed stays, and **anything held is left off the bar**, in both cases above. No bar
   change is made while ending. Whether the editor comes back, and the red "macro no longer exists" line, are as today.

### The panel
9. The status line under the icon ("Ring X is placed. Place this action somewhere else or unbind it." and "Place Ring X
   somewhere else or unbind it.") is removed, and the panel keeps one height. Blizzard's window has neither.
10. Footer:

| State | Footer |
|---|---|
| Nothing held | B Back |
| Placing, action held | B Back |
| Moving | X Unbind · B Cancel |

### Safety rule that stays
A **failed** press still loses nothing it can save: if the held thing can't go on a slot, that slot's old action is
put back, or named in red when it can't be.

## Design
None. Reference: the user's screenshot of Blizzard's window holding a replaced action (2026-12-22) shows
"Y Edit Action Bar · B Back", no Unbind and no status line.

## Data & SavedVariables
None.

## Events / APIs involved
No new ones. Blizzard's behavior was read in `Blizzard_GamepadActionBars/ActionBarEditFrame.lua`: `CaptureActionInput`,
`PlaceOrClearHeldActionCapturedInputHandler`, `UndoEdit`, `ExitActiveMode`, `OnHide` and `SetUpInfoFrameFooters`.

## Combat & taint considerations
- Fewer bar changes than today: only B while moving still writes to the bar as placing ends, always out of combat.
- Combat and loading screens no longer trigger any `PickupAction` or `PlaceAction`.
- `GamepadActionBarEditFrame` is still never called, hooked or named.

## Unproven client behavior
None. B while moving uses the re-pick and `PlaceAction` confirmed out of combat in spec 033 (P12, `docs/client-facts.md`).
Spec 033's accepted risk for pet actions, flyouts and equipment sets (P14) still applies to moving them. Its loading
screen risk (P15) no longer applies.

## Addon communication
None.

## Edge cases
- Placing the ring over a spell and then pressing that slot again swaps them back: the ring is now held, and B
  leaves it off the bar.
- Moving: if the held thing can't go back on the first slot (its spell or macro is gone, or something else filled the slot
  meanwhile), a red line names it and placing ends. Whatever is on that slot is left alone.
- A pet action or flyout 253 held while placing: B leaves it off the bar with no refusal, as Blizzard does.
- `/reload` or logging out while holding: the held action stays off the bar.

## Out of scope
- Blizzard's **Y Edit Action Bar**: opening its edit mode means driving `GamepadActionBarEditFrame`, which taints.
- Staying open after a move so another action can be picked up, as Blizzard's edit mode does.
- Dragging a ring card with the mouse, and the ring editor's own Move mode.

## Acceptance criteria
- [ ] AC1: Placing: after the ring replaces an action, B leaves the ring on its slot and the old action on none, makes no
  bar change, prints nothing, and brings the editor back (unit test).
- [ ] AC2: Placing, chain of two or more replacements: B keeps every placement, and only the last held action is off the
  bar (unit test).
- [ ] AC3: B with nothing held changes nothing (unit test).
- [ ] AC4: Moving: B straight after the pick-up puts the ring back on its slot. After placing it over another action,
  B puts that action on the ring's old slot and the ring stays on the new one (unit test).
- [ ] AC5: Moving: when the held thing can't go back, or the first slot is no longer empty, the red line names it, the
  slot is left alone and placing ends (unit test).
- [ ] AC6: X with no trigger gives the locked refusal while placing, and unbinds while moving with spec 033's chat
  lines and refusals (unit test).
- [ ] AC7: Each ending in behavior 8 keeps every placement, leaves the held thing off the bar and calls no bar or cursor
  function, in both cases. The editor returns or stays closed as in spec 033 (unit test).
- [ ] AC8: The footer matches the table in every state. The panel has no status line and one height (unit test).
- [ ] AC9: A failed press still puts the slot's old action back, or names it in red (unit test).
- [ ] AC10: TOC version is 0.10.1. `CHANGELOG.md` and `README.md` ("New in 0.10.1" and the controller tips) describe the
  new B and X. README's sections follow the CLAUDE.md rules. `check.sh` exits 0.
- [ ] AC11 (in game): Put a ring over a spell and press B: the ring stays and the spell is off the bar, the same as
  placing a spell with Blizzard's spellbook. The panel and footer match Blizzard's window, except for its Y prompt.
- [ ] AC12 (in game): Pick the ring up and press B: it's back. Pick it up, place it over a spell, press B: they've swapped.
- [ ] AC13 (in game, `/reload` first): Replace a spell, then end with Escape, with combat starting, and with a loading
  screen: the ring stays, the spell is off the bar, and there's no failed-action message. The bar casts normally.

## Open questions
None.
