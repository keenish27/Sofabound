# Test plan 010: Ring fixed 8 slots

Spec: docs/specs/010-ring-fixed-slots.md
Tasks: docs/tasks/010-ring-fixed-slots.md
Branch: spec/010-ring-fixed-slots
Client: WoW Forever, Interface 16001. Release under test: v0.6.2

Automated checks already passed: luacheck 0 warnings / 0 errors (33 files); busted 939
passing / 0 failures / 0 pending with the Blizzard export; TOC and CHANGELOG both 0.6.2.
This plan covers only what the client can show (AC10, AC11).

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED message**. Do not look for taint.log.

Tags: **[E]** essential, **[N]** nice-to-have. Steps marked **RECORD** need an exact answer
written down; they settle the "Unverified" items from T2's Record.

What you need:
- 3 things for the ring with different icons (two bag items and a spell).
- A way to enter combat safely (training dummy or weak mob).
- The ring macro on an action bar (`/cc ring macro`, drop it on a slot) from spec 008.

## A. Install and setup

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Exit WoW. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` **delete** the `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (only that folder). | `AddOns/Couchcraft/` has the `.toc` and 15 `.lua` files (same list as 0.6.1). | AC10 |
| A2 | E | Log in. | Login line shows v0.6.2. Addon enabled, not "Out of date". No Lua popup. | AC10 |
| A3 | E | `/console scriptErrors 1`, then `/reload`. | No Lua popup in any later step. | all |
| A4 | E | `/cc ring clear`, then `/cc ring add` three things (item, item, spell). `/cc ring list`. | List shows 3 entries. | setup |

## B. Three-entry ring, out of combat

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | **RECORD** Tap the ring macro slot. Look at the ring art. | Icons sit inside segments 1 (top), 2 (up-right) and 3 (right) of the wheel art, not spread 120 degrees apart. Segments 4-8 look dimmed like Blizzard's disabled segments. Note: dimmed art (atlas exists) or faint dark squares (fallback look). | AC10 |
| B2 | E | Point the stick at each of segments 1, 2, 3. | The highlight covers that segment and the center shows that entry's name. | AC10 |
| B3 | E | **RECORD** Point the stick at each of the dimmed segments 4, 5, 6, 7, 8. | No highlight, center shows the idle text (empty), same as inside the dead zone. Does the dimmed art line up exactly with segments 4-8 (no offset, no wrong rotation)? | AC10 |
| B4 | E | Point at segment 5 (down), then let go. | The ring closes and nothing is used (no item/spell cast, no error). | AC10 |
| B5 | E | Point at segment 2, let go. | Entry 2 is used. | AC10 |
| B6 | N | Hold the stick still near the center (inside the dead zone), let go. | Ring closes, nothing used. | AC10 |

## C. Fixed positions

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | Open the ring with 3 entries; note where slot 3 is (right). Close. `/cc ring add` two more, reopen. | Entries 1-3 are in exactly the same places; entries 4 (down-right) and 5 (down) appear in their own segments and those segments are no longer dimmed. | AC10 |
| C1b | E | With Blizzard's ring art showing, look at each icon. | Each icon sits in the middle of its wheel segment, not bunched near the ring's center (post-build fix). Diagonal icons may sit a few px further in than the straight ones; note it if it looks off. | AC10 |
| C2 | N | Fill the ring to 8 entries. | No dimmed segments; looks as in 0.6.1. | AC10 |
| C3 | N | `/cc ring remove 1`. Reopen. | Later entries shift down one slot; the last segment is now dimmed. | AC10 |

## D. In combat (3-entry ring again)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | `/cc ring clear` and re-add 3 entries out of combat. Enter combat. Tap the macro slot. | Ring opens with 3 icons and 5 dimmed segments. No "Interface action failed", no ADDON_ACTION_BLOCKED, no Lua error. | AC11 |
| D2 | E | In combat, point at slot 1, 2, 3 and let go on each in turn (one tap each). | Each uses its own entry normally. | AC11 |
| D3 | E | In combat, point at slot 5 and let go. | Nothing is used; ring closes. | AC11 |
| D4 | N | In combat, point at slots 4, 6, 7, 8 and let go on each. | Same: nothing used. | AC11 |
| D5 | E | Leave combat; check chat for errors. | No Lua popups, no blocked-action messages during all of section D. | AC11 |

## E. If the dimmed art is missing (fallback)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | N | Only if B1 showed faint dark squares: confirm the whole ring uses plain squares (no mixed Blizzard wheel art), with a faint dark box in each of slots 4-8. | Whole-ring fallback look; behavior in B2-B5 and D unchanged. | AC10 |

## Report back
- B1 look: dimmed Blizzard art or fallback squares.
- B3 alignment of dimmed art with segments 4-8.
- Any failing step number with what you saw.
