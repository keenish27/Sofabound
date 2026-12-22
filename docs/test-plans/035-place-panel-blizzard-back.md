# Test plan 035: Place panel: B keeps your changes, like Blizzard

Spec: docs/specs/035-place-panel-blizzard-back.md
Tasks: docs/tasks/035-place-panel-blizzard-back.md
Branch: spec/035-place-panel-blizzard-back
Client: WoW Forever, Interface 16001. Release under test: 0.10.1

Automated: AC1-AC10 are covered (luacheck clean, busted 5389 passing, 0 pending). This plan covers AC11-AC13.

**Replaces** spec 033's D5, D7, D9 (its B part), D13, D14, D15, D17 and E1-E4, which expect the old undo. The status
line and `X Unbind, B Cancel` footer in 033's D4, D6 and D16 are also out of date.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something not seen.
- **ESSENTIAL** = minimum if short of time. **RECORD** = write down the exact result.
- Keep `/console scriptErrors 1` on. Watch for Lua errors, "Interface action failed" and blocked-action popups.
- "Interface action failed" shows once per load: **`/reload` before each step marked (reload)**.
- On any failure write the step ID, the exact message, and whether you did `/reload` since install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/` in. Do not copy over it.
2. Remove any `SofaboundProbe` folder. Log in, `/reload`. Sofabound shows 0.10.1.

## Setup

- Controller, Enable Gamepad UI (Beta) on, a keyboard within reach. Open the editor with `/sofa rings`.
- Pick a ring, and two spells you can spare, **S** and **T**, on two bar slots. You can get them back from the spellbook.
- **Press Y** below means: on the ring in the editor. "Slot of S" means that button, with its triggers.
- **Reset** before each step: use the spellbook to put S (and T) back on their slots, and check the ring is **not** on
  them. If the first press lands on the ring itself, you are moving it (group C), not placing it.

## A. Endings while holding a spell (AC13, ESSENTIAL)

Each step: Reset, `/reload`, press Y, press the slot of S (you now hold S), then end as below. Expected every time:
the panel closes, **the ring stays** on S's slot, **S is on no slot**, nothing is stuck on the cursor, no red line, no
failed-action message, no Lua error. Then cast another ability from the bar, in and out of combat: it works.

- **A1 (reload, RECORD)** Press **Escape**. The editor stays closed.
- **A2 (reload, RECORD)** Start **combat**: walk into an enemy so it attacks you (the 8 buttons are taken by the panel).
  The editor stays closed, also after combat.
- **A3 (reload, RECORD)** A **loading screen**: walk into an instance entrance or portal, or right-click your
  Hearthstone with the mouse. Check the bar again after one more `/reload`.
- **A4 (reload, RECORD)** Type **`/reload`** while still holding S. Expected: ring stays, S off the bar. In 0.10.0 the
  held action came back to its slot, cause unknown: **write down where S is** either way.
- **A5 (RECORD)** The same as A4, but **log out** and back in.
- **A6** **Alt-Z** (hide UI), then Alt-Z again. The panel doesn't come back.

## B. Placing: B keeps your changes (AC11, ESSENTIAL)

- **B1 (reload, L)** Compare with Blizzard first: from the spellbook, place a spell over S, then press B while its
  window holds S. Note the window and where S ends up. Reset.
- **B2 (L, RECORD)** Press Y, press the slot of S. Expected: the panel shows S (icon, name, tooltip), **no line of text
  under the icon**, the same height as before the press, footer **B Back** only. It matches Blizzard's window from B1,
  except for Blizzard's Y prompt.
- **B3** Press **B**. Expected: the editor returns, the ring is on the slot, S is on no slot (as in B1), no chat line.
  Cast from the bar: normal.
- **B4** Chain. Reset. Press Y, slot of S (holds S), slot of T (S placed, holds T), then **B**. Expected: the ring is on
  S's old slot, S on T's old slot, only T off the bar.
- **B5** Reset. Press Y, slot of S, then **X** with no trigger. Expected: a red locked-button refusal, still holding S,
  nothing changed. Place S on an empty slot: it lands, placing ends.
- **B6** Press Y, then B at once: the editor returns and the bar is unchanged.
- **B7** Reset. Press Y, slot of S, type `/sofa rings`. Expected: the panel closes, the editor opens, ring stays, S off
  the bar.
- **B8** Reset. Press Y, slot of S, delete the ring's macro (`/macro`, the `SB Ring` one). Expected: placing ends, the
  editor returns, the red "macro no longer exists" line, S off the bar.

## C. Moving the ring (AC12, ESSENTIAL)

The ring must already be on a bar slot, **R**.

- **C1 (reload)** Press Y, press slot R. Expected: the ring is picked up, footer **X Unbind, B Cancel**, no text under
  the icon. Press **B**: the ring is back on R, the editor returns.
- **C2** Press Y, slot R, then slot of S (S is now held, footer unchanged), then **B**. Expected: they have **swapped**:
  the ring on S's slot, S on R. Cursor empty, no message.
- **C3** Press Y, the ring's slot, then an empty slot: it moves there, with the chat "placed" line.
- **C4** Press Y, the ring's slot, then **X**. Expected: the ring is removed, with the chat "removed" line. Then place
  it again, pick it up, press slot of T (holds T) and **X**: chat "Unbound T.".
- **C5 (reload, RECORD)** Pick the ring up, press slot of S, then start **combat**. Expected: the panel closes, the ring
  stays on S's slot, slot R stays empty and S is on no slot. No failed-action message; combat casting works.

## D. Optional (pet, flyout, equipment set: spec 033's accepted risk; mark U if you have none)

- **D1 (reload, RECORD)** For each you have: pick the ring up, press that action's slot, then **B**. It should land on
  the ring's old slot. A red "Couldn't put ... back" line means it didn't: record it.
- **D2** With one of them held while **placing**, press B: it's left off the bar, with no refusal.

## After the test

`/fix-results` should update "Ending a placement while an action is held" in `docs/client-facts.md` with A1-A6: that
entry describes 0.10.0's undo.

## Results

### 2026-12-22, version 0.10.1 (branch commit f36cef3)

- Passed: A1, A2, A4-A6, B1-B8, C1-C5. The tester gave details for A1-A6 and B1, and reported the rest together
  as "all tests passed as expected".
- **A1**: the panel closed, the ring stayed placed, and S was no longer held. **A2, A4, A5 and A6** gave the same result.
- **B1** (Blizzard's window): Divine Intervention placed over Ring 2, then B while holding Ring 2. Divine Intervention
  stayed on the bar, and Ring 2 went away with the window.
- **D1, D2** (optional): covered only by the overall pass. Which action types were tried wasn't said, so none is
  recorded as confirmed.
- **A3** untested. **Risk accepted by the user, 2026-12-22:** a loading screen while holding a replaced action.
- No failures reported.
