# 025: Ring close rules like Blizzard's flyout, and no bumper paging

Status: Approved
Client: 16001
Version bump: patch (0.9.1 → 0.9.2)

Builds on specs 008, 011 and 023, released in v0.9.1. Build from `main`.

## Goal
A ring or flyout stays open until the player does something, as Blizzard's controller flyout does.
Today it sometimes closes about 0.2 seconds after opening, out of combat, again and again until
whatever caused it goes away.

### Why it happens (found 2026-12-02)
The window check from spec 008 (`Rings.OnWatch` → `Rings.IsWindowOpen`, every 0.2 s while a ring is
open) closes the ring whenever a window **is** open, not when one **opens**. It counts any UI panel,
any visible frame named in `UISpecialFrames` (except tooltips), an open bag and the world map. If any
of these is already showing when the ring opens, including a frame that's stuck, see-through, off
screen or another addon's, every ring closes 0.2 s after opening. It's insecure code, so it does
nothing in combat, which is why rings behaved in combat and broke again once combat ended (user's
report, 2026-12-01).

### What Blizzard does (export, read only)
Blizzard's gamepad flyout (`Blizzard_GamepadActionBars/FlyoutRadial.lua`, `GamepadFlyoutMixin`) has no
window check. It closes when **any** gamepad button goes down (a frame later, and not if that press
reopened a flyout), when the stick returns to center after a selection (using it), and on a few events
(`Blizzard_ActionBar/Shared/SpellFlyout.lua`: action bar page change, pet stable, smart navigation's
close). A window that opens without a button press leaves it open.

## User stories
- As a controller player, I can open a ring or flyout and it stays open while I aim, whatever windows
  are showing.
- As a controller player, pressing any controller button closes an open ring after that button does
  its normal action, like Blizzard's flyout.
- As a controller player, LB and RB no longer switch between rings. (The user may bring paging back
  later in another form, such as pages within one ring. Not between rings.)

## Behavior

### 1. No window check
- Remove the window check: open UI panels, `UISpecialFrames`, bags and the world map no longer close a
  ring, in or out of combat.
- So a window opened by keyboard or mouse, or one that opens by itself (loot, an invite, a ready check,
  a popup), leaves the ring open. Blizzard's flyout behaves the same way. This was accepted by the
  user (2026-12-02).
- **Exception: Sofabound's own ring editor.** While the ring editor window is shown, an open ring
  closes within 0.2 s, as today (user decision, 2026-12-02). The ring holds B and the camera stick,
  which the editor's controller navigation also uses. Only the editor counts; no other window does.
  Out of combat only, like today.

### 2. More buttons close the ring
Spec 023 item 6 (close just after the release of a press that started while this ring was open) stays
the same, including closing on the **release** rather than the press, the "held when the ring opens"
rule and the one-check exception at opening. Only the list of buttons grows (user decision,
2026-12-02):

| Buttons | Key names | Today | After |
|---|---|---|---|
| A, B, X, Y | `PAD1`–`PAD4` | close | close |
| D-pad | `PADDUP`, `PADDDOWN`, `PADDLEFT`, `PADDRIGHT` | close | close |
| Bumpers | `PADLSHOULDER`, `PADRSHOULDER` | page rings | close |
| Triggers | `PADLTRIGGER`, `PADRTRIGGER` | nothing | close |
| Stick clicks | `PADLSTICK`, `PADRSTICK` | nothing | close |
| Menu buttons | `PADFORWARD`, `PADBACK` | nothing | close |

- These are every gamepad button name in Blizzard's export. The button still does its normal action.
- Triggers held to reach a trigger bar: a trigger that's already down when the ring opens counts as
  held, so opening a ring from LT+X and letting go of LT doesn't close it. Pressing and releasing a
  trigger again does, unless the second tap closed the ring first.
- Out of combat only, like today. In combat, B and a second tap still close the ring.
- Never use gamepad button handlers (`OnGamePadButtonDown`): in game they blocked jump and abilities.

### 3. No bumper paging between rings
- Remove spec 011's paging between rings: while a ring is open, LB and RB are no longer bound by the
  ring. They do their normal action, and (item 2) close the ring on release.
- Remove what exists only for paging: the two page buttons (`SofaboundRing_PagePrev`,
  `SofaboundRing_PageNext`) and their snippet, the bumper override bindings in the open snippet, the
  page order (`page-count`, `page-<i>`, `Ring.SetPageOrder`, `Rings.lua`'s `RewritePageOrder`) and its
  refreshes, and the "skip flyouts" rule. The planner decides what else in the session code only
  served paging (e.g. a session that shows a ring other than its opener) and can be simplified, as long
  as every other behavior stays.
- Unchanged: opening another ring closes this one first; B and the second tap; the death, vehicle and
  pet battle state driver; the camera hold after closing; Alt-Z rules from spec 023.
- Unchanged: **the ring editor's** LB and RB, which switch between rings in the editor. That's not
  ring paging.
- Update the README's ring section (it says LB and RB show your other rings and skip flyouts) and any
  help text that mentions paging.

## Data & SavedVariables
None. No saved setting controls paging or the window check.

## Events / APIs involved
- `IsKeyDown(key)` for the keys above (already used for the first eight; new keys are untested, see below).
- Removed: `GetUIPanel`, `UISpecialFrames`, `IsAnyBagOpen`, `WorldMapFrame` reads in `Rings.lua`
  (drop them from `.luacheckrc` if nothing else reads them).
- The ring editor's own frame, read through the RingEditor module for the editor check.

## Combat & taint considerations
- Everything removed is either secure setup (page buttons, bindings, attributes) done out of combat, or
  insecure reads. Removing them adds no new combat or taint risk.
- The press check and the editor check stay insecure and out of combat only, closing through
  `Ring.CloseAll` (which does nothing in combat).
- The open snippet still sets the B override (unless `bars-watched`); it only stops setting the two
  bumper overrides. The close-all snippet's `ClearBindings` is unchanged.
- No Blizzard frames, binding groups or gamepad handlers are used.

## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
| `IsKeyDown` reads the bumpers, triggers, stick clicks and menu buttons (`PADLSHOULDER`, `PADRSHOULDER`, `PADLTRIGGER`, `PADRTRIGGER`, `PADLSTICK`, `PADRSTICK`, `PADFORWARD`, `PADBACK`) out of combat, from `OnUpdate`, and each still does its normal action | Spec 023 confirmed only A, B, X, Y and the D-pad (also with LT held) | Chat probe below. **Pass:** each button prints `true` when pressed and `false` when released, also while holding LT, and still does its usual thing (e.g. the menu button opens the game menu). **Fail:** a button prints nothing, stays `true`, or stops working. | passed (2026-12-02): all eight printed `true` on press and `false` on release, alone and with LT held. Whether each still did its normal action wasn't reported; reading with `IsKeyDown` doesn't block input (spec 023), and AC5 checks it in game. |

Probe (out of combat, no ring open; paste as one line):

```text
/run local s={}CreateFrame("Frame"):SetScript("OnUpdate",function()for _,n in ipairs({"LSHOULDER","RSHOULDER","LTRIGGER","RTRIGGER","LSTICK","RSTICK","FORWARD","BACK"})do local d=IsKeyDown("PAD"..n)if d~=s[n]then s[n]=d print(n,d)end end end)
```

Remove it with `/reload`. If some buttons fail, those stay off the list and the rest go ahead.

## Addon communication
None.

## Edge cases
- A window already open when the ring opens (the reported bug): the ring stays open.
- A ring opened while the ring editor is open closes within 0.2 s. Opening the editor with
  `/sofa rings` while a ring is open closes the ring.
- A ring opened from a bumper, trigger or stick-click binding: that button is held at opening, so it
  doesn't close the ring until it's released and pressed again.
- The Auction House with a ring open: LB/RB switch AH tabs (spec 004) and close the ring.
- Combat: unchanged; nothing new closes in combat. After combat, the press check takes new readings
  as today.
- Upgrading from 0.9.1: no saved data changes. The old page-button global names are simply no longer
  created.

## Out of scope
- Paging within a ring, or any new use of the bumpers inside a ring.
- Closing on a press instead of a release.
- Closing on keyboard or mouse input.
- Closing on Blizzard's other flyout events (page change, pet stable).
- The failed-action message on our Options page in combat.

## Acceptance criteria
- [ ] AC1: With any UI panel, `UISpecialFrames` frame, bag or the world map shown, a ring and a
  flyout open and stay open (unit test; and in game with bags open).
- [ ] AC2: While the ring editor is shown, an open ring closes within 0.2 s, out of combat (unit test).
- [ ] AC3: `Rings.lua` no longer reads `GetUIPanel`, `UISpecialFrames`, `IsAnyBagOpen` or
  `WorldMapFrame` (static test).
- [ ] AC4: `RingPress.KEYS` holds exactly the 16 keys in the table above (unit test), minus any the
  probe fails.
- [ ] AC5: Pressing and releasing each new button with a ring open closes it out of combat, and the
  button still does its normal action (in game). A button already held when the ring opens doesn't
  close it until pressed again, including LT when opening from a trigger bar (unit test and in game).
- [ ] AC6: The open snippet binds no bumpers; no page buttons, page snippet or page attributes exist,
  and `SofaboundRing_PagePrev`/`_PageNext` are never created (unit and static tests).
- [ ] AC7: With a ring open, LB and RB don't show another ring (in game, both styles).
- [ ] AC8: Unchanged behavior still works: second tap uses and closes, B closes, opening another ring
  closes the first, death/vehicle/pet battle close, camera hold, empty ring opens the editor (existing
  tests pass; spot check in game, in and out of combat).
- [ ] AC9: The ring editor's LB/RB still switch rings in the editor (in game).
- [ ] AC10: README and help text no longer mention paging between rings.
- [ ] AC11: No Lua errors, "Interface action failed" or blocked-action messages during the in-game test
  (`/reload` before each try).

## Open questions
None.
