# Tasks for 043: Press A to use a slice
Spec: docs/specs/043-press-a-to-use.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Use the lit slice with A, and close with B | none | yes | no | done |
| T2 | Add the button hint, its setting and the new choice names | T1 | yes | yes | done |
| T3 | Make a second tap only close the ring | T2 | yes | no | done |
| T4 | Update the README, CHANGELOG and What's New | T3 | no | yes | todo |

Why this order: slices, macros included, can be used in both modes after every task. Until T3 a second tap also still uses a slice,
so nothing is lost while A arrives. T2 comes before T3 so that no commit offers "Flick or Tap" or "Tap Only" when tapping can't use a slice.

## Shared decisions
### Modes and the session flag
- `RingFlick.Refresh` sets two header attributes, out of combat only: `flick-enabled` (as today) and `press-enabled` (the option is
  off, and rings are on and available). Never both.
- `press-open` on the header means **the open session is a Press A one**. The open snippet sets it before it shows the ring frame,
  and `CLOSE_ALL_SNIPPET` clears it. The flick snippet, the A button, `Ring.GetFlickAim`, `RingPress`'s reader and the hint all go by it through
  `Ring.IsPressOpen()`, never by the saved option. A mouse click can change the option while a ring is open (Settings without
  controller focus doesn't close rings), and an open ring must keep the mode it opened with.
- If another addon owns the A button's name, there's no A button, and the open snippet leaves `press-open` unset. The stick keys are still
  bound, so that session works as Flick.

### The lit slot
One rule, for the display and for A: **the header's stored `flick-aim`, else the slot the live stick points at past `RingMath.DEAD_ZONE`.** A slot
past the ring's slice count is empty: nothing is lit and A does nothing.
- The aim is stored by the flick snippet, with Flick's own rules. In a Press A session the final release keeps it, or clears it if the slot is empty.
- The live stick only counts while nothing is stored: a stick already pushed at the opening, or no stick keys at all.
- A key's release with no stick key marked stores nothing in a Press A session. It's the end of a push from before the opening, and
  Behavior 9 says nothing stays lit then.

### The A button
One button for all rings, `SofaboundRing_Use` (`Ring.USE_NAME`), made with the header and kept as frameref `ring-use`. It reads the opener's slices
through `ring-<opener-index>`, as the flick buttons do. It gets both edges but **acts only on the press**: `useOnKeyDown` is always true on
it, which outranks `ActionButtonUseKeyDown` (export: `SecureActionButton_ShouldUseOnKeyDown`). Every event clears its action values first, and a release is
always cancelled. So the release of the press that opened a ring on A does nothing, and nothing runs twice.

### Release and docs
The TOC stays at 0.12.1 and there's no release step. T2 adds one file line to the TOC. T4 edits the existing 0.12.1 CHANGELOG entry. Until T4,
What's New and the README describe the old rules: that's expected.

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1 | T1 (what each saved value does), T2 (names) |
| AC2 | T3 |
| AC3, AC4, AC5, AC6, AC7, AC8, AC9, AC10 | T1 (T3 repeats AC9 for the new second tap) |
| AC11, AC12 | T2 |
| AC13 | T2 (settings, picker), T3 (red texts, search test), T4 (README, CHANGELOG, What's New) |
| AC14 | T4 |
| AC15, AC16 | verify step, then the in-game test |
| AC17 | every task |

## Carry to test plan
The addon-tester writes `docs/test-plans/043-press-a-to-use.md` in the verify step, for specs 042 **and** 043, and marks test plan 042 as replaced by it.
- **First, with a `/reload` before each try:** N1 (A on a spell, in and out of combat), N2 with M1, M2, M3 and M5 (macros by A **and** by flick, by name and
  by index), N3 (no jump and no bar action on A's press or release, with an ability on A and with none), N4 (B with an ability on it).
- Also under N1 and N3: with the bags open and focused, A uses the slice and doesn't click the bags.
- Also there: with the Auction House's Buy dialog up (use a cheap item), open a Press A ring, wait a second and press A. The slice is used and nothing is bought.
- Also there: with a ring open and a slice lit, a second player sends a party invite; press A. Pass: the slice is used and the invite stays. **Not
  separately accepted by the user:** Blizzard's pop-up may take A from an open ring.
- The same with the Buy dialog up for a very cheap item: let the invite time out without pressing anything, then `/dump GetBindingAction("PAD1", true)`. Pass: it
  names `SofaboundRing_Use`, and A buys nothing. **Not separately accepted by the user:** worst case, A buys the item. If it fails: out of combat, close the
  ring from `Rings.lua`'s watcher when a Press A session no longer owns PAD1.
- A stick held before the ring opens, then let go: nothing should stay lit (Behavior 9). A rare miss is a known client quirk (see the spec's decisions).
- **Then:** AC15's seven kinds; M4; a ring placed on A and one placed on B (AC10); A with nothing lit, in and out of combat (AC7); lit after letting go,
  a new push, an empty slot, a stick pushed before opening (AC4, Behavior 9); second tap in both modes (AC2); Flick unchanged (AC3).
- **Hint:** `/dump CONTEXT_ACTION_LABEL_USE` and `/dump FRAME_ACTION_CLOSE`; both gaps by eye; a two-line name on the bottom slice; a flyout near the top edge and
  one in the middle; how much of the bottom bars the Ring hint covers; setting off and on; Gamepad UI off; an opening in combat; Alt-Z.
- **Hint in combat:** in one fight, open a flyout mid-screen, then one near the top edge. The hint is above, then below, with no error. If it fails: build one
  hint above and one below, and show the right one. Then record in `docs/client-facts.md` that our own unprotected frames, anchored to UIParent or each other,
  can be moved and shown from OnShow during the secure open in combat (also test plan 023, Gate A).
- **Second tap:** with the ring's macro on a real bar button, in both modes, in and out of combat, and on a macro slice: the ring only closes, with no red text.
- **Flyout tooltip:** light a slice and let go of the stick. Its tooltip shouldn't go away by itself in normal play while the slice is lit.
- **Settings:** the Rings page now has five rows, with Ring Editor last. The new row greys as soon as Use Slices With changes, keeps its tick, and Defaults resets it.
- **Steps of test plan 042 to replace:** the "Second tap" definition; S1 (three new notes); S3 (set **Flick**); C3 (one note, both modes); all
  of E (a second tap closes, with no red text); G3 (flick each kind, then A on each). Run A, B and F by flick, and repeat A2, A3 and A4 with A.
  The rest of 042's steps carry over.
- Record N1-N4 and M1-M5 in the two specs, and what other specs need in `docs/client-facts.md`.

## Gaps
N1-N4, M1-M5 and D1 are accepted untested (user, 2026-12-24 and 2026-12-25). N5 (Blizzard pop-ups and A) is untested and **not accepted**.

## Questions for the user
none
