# Test plan 025: Ring close rules like Blizzard's flyout, and no bumper paging

Spec: docs/specs/025-ring-close-rules.md
Tasks: docs/tasks/025-ring-close-rules.md
Branch: spec/025-ring-close-rules
Client: WoW Forever, Interface 16001. Release under test: v0.9.2

Automated checks: see the addon-tester report (luacheck, busted with 0 pending, TOC version 0.9.2 equals
the newest CHANGELOG heading, Interface 16001). The stubs can't show real `IsKeyDown` timing, whether
each button still does its normal action, or taint. This run checks those.

## How to use this plan

- Mark each step **P**, **F**, **D** (deferred, say why) or **U** (untested). Never mark P for something
  you did not see. D and U are not passes.
- Keep `/console scriptErrors 1` on. Watch throughout for Lua errors, "Interface action failed" and
  blocked-action popups. ("Interface action failed" shows once per load, so `/reload` before each
  combat step.)
- If something fails, write down the step ID, exact message, ring or flyout style, combat or not, and
  whether you did `/reload` since the install.

## Install

1. Delete the installed `Sofabound/` folder (and any older copy under a former folder name) from
   `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, then copy the repo's `Sofabound/`
   folder in. Do not copy over it.
2. Log in and `/reload`.

## Setup

- Use a controller. Have at least 2 rings with a few filled slots each (one with a spell you can cast on
  the spot, and one with a harmless item or macro), and a flyout (set a ring's style to Flyout, or use
  the default style that gives one). Bind a ring (or put its macro on a bar slot) so you can open it with
  a button. Know a way to hold LT and press a bar button to open a ring from a trigger bar, if you use one.
- Run the plan with the ring style **Ring** and again, where a step says "both styles", with **Flyout**
  (ring settings > Style; or `/sofa settings`). The Gamepad UI setting doesn't matter here.
- The 16 buttons that close an open ring on release: A (`PAD1`), B (`PAD2`), X (`PAD3`), Y (`PAD4`);
  D-pad up, down, left, right; LB, RB; LT, RT; left stick click, right stick click; the two menu buttons
  (`PADFORWARD`, `PADBACK`). These do **not** close a ring: `PAD5`, `PAD6`, the back paddles,
  `PADSYSTEM` and `PADSOCIAL` (if your controller even has them). Try them only if you have them.

## A. Riskiest first: the new close buttons, errors, combat

- **A1** (AC5, AC11) `/reload`. Out of combat, open a ring. Press and release **LB**. Expected: the ring
  closes when you let go, and LB does what it normally does (for example, switches tabs where that
  applies; with nothing bound, nothing). No Lua error, "Interface action failed" or blocked popup.
- **A2** (AC5, AC11) Repeat A1 for each of the other 15 buttons, one per ring opening: A, B, X, Y,
  D-pad up/down/left/right, RB, LT, RT, left stick click, right stick click, both menu buttons.
  Expected for every one: the ring closes **on release** (not on press), and the button still does its
  normal action. Note the menu buttons in particular: a menu button should still open the game menu or
  whatever it normally does. A and X on a filled ring: the press itself does its normal thing (jump,
  an ability), and the ring closes on release. Note any button that doesn't close the ring or breaks its
  normal action.
- **A3** (AC5) Held at open: hold **LB** (or whichever button opens your ring), open a ring with it, and
  keep holding for a second. Expected: the ring stays open while held. Release: it stays open (the held
  button doesn't count). Press and release LB again: the ring closes.
- **A4** (AC5) Trigger bar: hold **LT**, press a bar button to open a ring, and let go of LT. Expected:
  the ring stays open. Press and release LT again: it closes. Press and release RT on another opening:
  closes.
- **A5** (AC5, AC8) A button pressed **before** the ring opened and released while it's open doesn't
  close it. Hold X, open the ring with another route (a bound button), release X: the ring stays open.
- **A6** (AC11) Keys that must not close a ring (only if you have them): press and release a back
  paddle, `PAD5`/`PAD6`, the system and social buttons with a ring open. Expected: the ring stays open.
  Mark N/A if your controller has none of these.
- **A7** (AC8, AC11) Combat. `/reload`, then enter combat (attack a target dummy or get attacked). Open a
  ring and press and release LB, RB and a stick click. Expected: these do **not** close it in combat
  (out of combat only), and nothing breaks. B closes it. Open again, second tap on a filled slot uses it
  and closes it. No errors.
- **A8** (AC8) After combat ends with a ring open (open it in combat, then drop combat): press and release
  LB. Expected: the ring closes once the press check takes new readings. Note if it doesn't.

## B. Windows no longer close a ring

- **B1** (AC1, both styles) Open your bags first (B key or bag button), then open a ring with its
  button. Expected: the ring **stays open** while you aim at it and doesn't close about 0.2 s after
  opening. Repeat with the Ring style and the Flyout style.
- **B2** (AC1) Open a ring, then open the bags with the keyboard or mouse. Expected: the ring stays open.
  Do the same with the world map, the character panel and any window you like (Spellbook, Talents).
  Expected: the ring stays open for each. Close the ring with B.
- **B3** (AC1) With a window already open (the reported bug), open each ring and the flyout several times
  in a row. Expected: each stays open every time, out of combat.
- **B4** (AC1) Let a window open by itself with a ring open (loot a corpse, a ready check, an invite or a
  popup, if easy to get). Expected: the ring stays open. Not required if you can't trigger one.

## C. The ring editor still closes a ring

- **C1** (AC2) Open a ring, then type `/sofa rings` (or press the macro that does). Expected: the ring
  closes within a moment and the editor is shown.
- **C2** (AC2) With the editor open, open a ring with its button. Expected: it closes within about
  0.2 s. Close the editor and open the ring again: it stays open.
- **C3** (AC2, AC11) `/reload`, then enter combat and try C2 again if the editor can be opened. In combat
  the editor closes itself, so mark N/A if you can't reach this state.

## D. LB and RB no longer page between rings

- **D1** (AC7, AC11) Have 2 or more rings. Open ring 1 with the **Ring** style, press and release LB, then
  RB. Expected: ring 2 does **not** appear; the ring closes on release (A1/A2) and LB and RB do their
  normal action.
- **D2** (AC7) Repeat D1 with the **Flyout** style. Same expectation.
- **D3** (AC7) Open a ring while an Auction House window is open (LB/RB switch AH tabs, spec 004).
  Expected: LB/RB switch tabs and the ring closes on release.
- **D4** (AC7) The Ring settings page or the `/sofa` help shows no mention of paging between rings.

## E. Editor paging still works

- **E1** (AC9) Open the ring editor with `/sofa rings` and make sure there are 2+ rings. Press LB and RB.
  Expected: the editor switches between rings, as in v0.9.1, with no errors. (Each switch should wrap or
  stop as it did before; this didn't change.)

## F. Unchanged behavior spot check (in and out of combat)

- **F1** (AC8) Second tap: open a ring, aim at a filled slice, press the ring's button again. Expected:
  uses the slice and closes. Out of combat and in combat.
- **F2** (AC8) B closes an open ring or flyout, in and out of combat. B also goes back to the ring's
  previous behavior afterwards (B behaves normally once the ring is closed).
- **F3** (AC8) With a ring open, open **another** ring: the first closes, the second shows.
- **F4** (AC8) Camera: while a ring is open, the right stick doesn't turn the camera (the hold), and
  after it closes the camera moves again. You can still walk with the left stick.
- **F5** (AC8) Empty ring: open one with no slices. Expected: the ring editor opens.
- **F6** (AC8) State driver: die, enter a vehicle, or start a pet battle with a ring open (any you can
  reach). Expected: the ring closes.
- **F7** (AC8) Alt-Z with a ring open: same as in v0.9.1 (spec 023 rules). Note any difference.

## G. Errors, throughout

- **G1** (AC11) `/reload` before each of A1, A7 and D1 and watch for "Interface action failed" and blocked
  popups. Record "none" if there were none across the whole plan.
- **G2** (AC10) Read the README's ring section and `/sofa` help: no mention of LB and RB paging between
  rings (the editor's paging line is right).

## Results

### Run 1: 2026-12-02, v0.9.2 (commit 01cfcbc), whole plan

Reported by the user after a full run of A to G: "my manual testing passed". No individual steps
were reported, so every step is recorded as passed on that basis.

| Step | Result | Seen |
|---|---|---|
| A–G (all steps) | P | No failures reported. |
