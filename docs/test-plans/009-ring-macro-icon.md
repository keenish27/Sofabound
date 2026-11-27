# Test plan 009: Ring macro icon from slice 1

Spec: docs/specs/009-ring-macro-icon.md
Tasks: docs/tasks/009-ring-macro-icon.md
Branch: spec/009-ring-macro-icon
Client: WoW Forever, Interface 16001. Release under test: v0.6.1

Automated checks already passed: luacheck 0 warnings / 0 errors (33 files); busted 917
passing / 0 failures / 0 pending with the Blizzard export; TOC and CHANGELOG both 0.6.1.
This plan covers only what the client can show.

Signal for taint or errors (taint.log isn't written on Forever): **no Lua error popups, no
"Interface action failed", no ADDON_ACTION_BLOCKED message**. Do not look for taint.log.

Tags: **[E]** essential, **[N]** nice-to-have. Steps marked **RECORD** need an exact answer
written down; they settle the "Unverified" items from T2's Record.

What you need:
- A character that has a **0.6.0 account macro** `CC Ring 1` (made by `/cc ring macro` on v0.6.0).
  If you no longer have one, skip section F and report it as skipped.
- 3 or more things for the ring with **different icons**: two bag items (e.g. a food and a
  potion) and a known spell.
- A second character (optional, for section G).
- A way to enter combat safely (training dummy or weak mob).

## A. Install and setup

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Exit WoW. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` **delete** the `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (only that folder). | `AddOns/Couchcraft/` has the `.toc` and all 15 `.lua` files, unchanged list from 0.6.0. | AC11 |
| A2 | E | Log in with no other addons. | Login line shows v0.6.1. Addon enabled, not "Out of date". No Lua popup. | AC11 |
| A3 | E | `/console scriptErrors 1`, then `/reload`. | None of the following steps produce a Lua popup. | all |
| A4 | E | `/cc ring clear`, then `/cc ring list`. | Ring is empty. | setup |

## B. Create the character macro (before touching any account macro)

Do section B on a character **without** a character macro named `CC Ring 1`. Leave a 0.6.0
account macro in place if you have one (it is used in section F).

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | `/cc ring add <bag item 1>` then `/cc ring add <bag item 2>` then `/cc ring add <spell>`. | Three "Added ..." lines. No macro exists yet, so nothing else is printed. | AC8 |
| B2 | E | **RECORD** `/cc ring macro`. | "The CC Ring 1 macro is on your cursor..." line. If an account macro exists, a second line: "An older account macro named CC Ring 1 also exists. It still works, but you can delete it in /macro." (once). Report any "couldn't create" or Lua error. | AC1, AC2 |
| B3 | E | **RECORD** Open `/macro`. Which tab holds the new "CC Ring 1": General or the character tab? Check the name is intact and the body is `/click CouchcraftRing1 ...`. | It is on the **character** tab (index above 120 on `/dump GetMacroInfo(121)` if you want to confirm). Report the tab. | AC1, AC10 |
| B4 | E | **RECORD** Look at the macro's icon in `/macro` and in the icon picker. | It shows bag item 1's icon (not a question mark). Report if it is a question mark. | AC1, AC10 |
| B5 | E | Drop the macro from the cursor onto an action bar slot (gamepad action bar). | It sits on the slot and the slot shows bag item 1's icon. Confirms `PickupMacro` works on a character macro. | AC1, AC10 |
| B6 | N | **RECORD** Run `/dump C_Macro.GetSelectedMacroIcon(121)` (use the real index if the macro is not at 121, found with `/dump GetMacroIndexByName("CC Ring 1")` on a character with no account macro, otherwise scan `/dump GetMacroInfo(121)`). | A table/number is printed. Report the value and its form (a file ID, or a path). Also run it on a question-mark macro in step D6 and report that form (134400 or a path). If it errors with "nil value", report: `C_Macro.GetSelectedMacroIcon` is missing on Forever and the fallback is in use. | AC10, open question |

## C. Icon follows slice 1 through ring edits

The macro from B is on a bar, with its icon matching slice 1 (bag item 1).

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | `/cc ring add <another item with a different icon>` (slice 1 does not change). | Normal "Added ..." line only. The action bar icon is still bag item 1's. | AC5 |
| C2 | E | **RECORD, key check** `/cc ring remove 1`. | "Removed ..." line only, no extra line. The macro icon in `/macro` and on the bar changes to the **new slice 1's icon** (old slice 2). | AC5, AC10 |
| C3 | E | **RECORD, key check: second edit** Immediately `/cc ring remove 1` again. | The icon changes **again** to the next slice 1. If the icon updated at C2 but not here, `EditMacro` set the icon without returning an index (decision 4); report it. | AC5, AC10 |
| C4 | E | **RECORD** `/cc ring add <item>`, `/cc ring remove 1`, then `/cc ring add <bag item 1>` while it is slice 1 only, repeating 2-3 edits that change slice 1. | Each change of slice 1 changes the icon at the same moment (no need to `/reload`). | AC5 |
| C5 | E | `/cc ring clear`. | "Ring 1 is now empty." The macro icon becomes the **question mark**. | AC5, AC10 |
| C6 | E | `/cc ring add <spell>` (slice 1 is a spell). | The macro icon becomes the spell's icon. | AC7 |
| C7 | N | `/reload`, then look at the macro icon without editing the ring. | Icon unchanged (nothing updates on reload). | spec rule 7 |
| C8 | N | After a relog, `/cc ring add <bag item>` as the first slice of an empty ring, immediately after login. | The icon shows that item's icon. **RECORD** if it shows a question mark (item data not ready right after login); then do another edit and report whether it fixes itself. | AC10, edge case |

## D. A hand-picked icon survives, question mark hands control back

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Ring has at least 2 entries. In `/macro`, select "CC Ring 1" and pick a **different** icon by hand (e.g. a sword). Save. | The bar slot shows your icon. | AC6 |
| D2 | E | `/cc ring remove 1`, `/cc ring add <item>`, `/cc ring clear`, `/cc ring add <item>`. | Your hand-picked icon stays through all four edits. | AC6, AC10 |
| D3 | E | `/cc ring macro` again. | Macro reused (one "CC Ring 1" on the character tab); your icon stays. Cursor line printed. | AC4, AC6 |
| D4 | E | Edit the macro body in `/macro` to a wrong line (e.g. add a space or change the text), keep your hand-picked icon, then run `/cc ring macro`. | The body is fixed back to `/click CouchcraftRing1 ...`; your icon stays. | AC4 |
| D5 | N | Pick your own icon, then pick the **exact icon** shown for slice 1 by hand, then edit the ring. | Treated as Couchcraft's (indistinguishable), may change. Accepted by the spec; just report what happens. | spec edge |
| D6 | E | In `/macro`, set the macro's icon to the **question mark**. Save. Do not edit the ring. | The icon stays a question mark until the next ring edit (no change on its own). | AC6 |
| D7 | E | Now `/cc ring remove 1` (or add/remove something that changes slice 1). | The icon switches to slice 1's icon. | AC6, AC10 |
| D8 | E | Set the question mark again, then run `/cc ring macro`. | The icon switches to slice 1's icon at the rerun. | AC4, AC10 |

## E. No macro, combat

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | In `/macro`, delete the character "CC Ring 1". Then `/cc ring add <item>`, `/cc ring remove 1`, `/cc ring clear`. | Only the normal ring lines. No new macro is created, no extra messages, no error. | AC8 |
| E2 | E | `/cc ring macro` again. | A new character macro is created with slice 1's icon (or the question mark if the ring is empty); cursor line printed. | AC1 |
| E3 | E | Enter combat. `/cc ring macro`, `/cc ring add <item>`. | Both refused with "Can't change rings in combat." No Lua error, no "Interface action failed". The macro icon is unchanged. | combat rule |
| E4 | E | Leave combat; edit the ring. | Works again; icon follows slice 1. Nothing is applied at the moment combat ends by itself. | spec rule 7 |
| E5 | N | **RECORD** Before this step, put the 30th macro on the character tab (fill slots with throwaway macros) and delete "CC Ring 1". Run `/cc ring macro`. Skip if too tedious. | "All character macro slots are full. Delete one and try again." and nothing is created. | AC3 |

## F. A 0.6.0 account macro is left untouched

Needs the old account macro from 0.6.0 (see "What you need").

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | E | Before starting: on the **General** tab, note the account "CC Ring 1": its icon (a question mark in 0.6.0) and body. Make sure no character "CC Ring 1" exists (delete it if needed). | Noted. | setup |
| F2 | E | **RECORD** `/cc ring macro`. | A **character** macro is created on the character tab. The account macro is not changed, not deleted, and not renamed. The "An older account macro named CC Ring 1 also exists..." line is printed **once**, after the cursor line. | AC2 |
| F3 | E | `/cc ring add <item>`, `/cc ring remove 1` and `/cc ring clear` a few times. Re-open `/macro` General tab. | The account macro's icon and body are exactly as noted in F1 (still a question mark). Only the character macro's icon follows slice 1. | AC2 |
| F4 | E | Tap the **account** macro on a bar slot (if you still have it on a bar). | It still opens the ring (same `/click`). No error. | AC2 |
| F5 | E | `/cc ring macro` again. | The character macro is reused (not duplicated). The "older account macro" line prints again. The account macro is still unchanged. | AC2, spec rule 4 |
| F6 | N | Delete the account macro, then `/cc ring macro`. | No "older account macro" line any more. | AC2 |

## G. Second character (optional)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| G1 | N | On a second character, build a ring whose slice 1 is a different item. `/cc ring macro` and drop it on a bar. | That character's macro shows **its own** slice 1 icon. Switching back to the first character, its macro still shows its own slice 1. | AC10 |

## H. Last checks

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| H1 | E | After all sections, `/cc ring list` and tap the macro's bar slot. | The ring opens and works as in 0.6.0 (spec 008). | regression |
| H2 | E | Throughout the plan: any Lua popups, "Interface action failed" or ADDON_ACTION_BLOCKED messages? | None. | AC10 |
| H3 | E | `/cc version`. | Prints 0.6.1. | AC11 |

## Report back

Reply with the recorded answers, at least:
1. B3: which tab the new macro is on; B4: whether the icon appears at creation.
2. B6: the form of `C_Macro.GetSelectedMacroIcon` (file ID or path), and for a question-mark
   macro (D6), whether it is `134400` or a path; or that it is missing.
3. C2/C3: does the icon update on the **second** ring edit?
4. C8: does an item show its icon right after login?
5. F3: is the 0.6.0 account macro left exactly as it was?
6. Any step that failed or was skipped.
