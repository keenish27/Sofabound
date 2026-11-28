# Test plan 012: Hide "Add ring" at the ring limit

Spec: docs/specs/012-hide-add-ring-at-max.md
Tasks: docs/tasks/012-hide-add-ring-at-max.md
Branch: spec/012-hide-add-ring-at-max
Client: WoW Forever, Interface 16001. Release under test: v0.7.1

Automated checks already passed: luacheck 0 warnings / 0 errors (39 files); busted 1332
successes / 0 failures / 0 errors / 0 pending with the Blizzard export; TOC `## Version: 0.7.1`
equals the newest CHANGELOG heading `## 0.7.1`. This plan covers only what the client can show.

## Setup

Install per CLAUDE.md "Installing" (delete the installed `Couchcraft/`, copy the repo's in), then
`/reload`. Run `/cc` to confirm the version line says v0.7.1. Open the ring editor from
Options (AddOns, Couchcraft, Edit rings) or the ring slash command. Use the controller for steps
that mention the D-pad. Start with fewer than 8 rings (delete extras if needed).

## Steps

| # | Do | Expected | AC |
|---|---|---|---|
| 1 | With 0 rings, open the editor. | Only "Add ring" in the tab column. | AC2 |
| 2 | Press A on "Add ring" to make ring 1, then keep adding until you have 7 rings. | "Add ring" is always the last tab. At 7 rings the tab list is Ring 1 to Ring 7 then "Add ring". | AC2 |
| 3 | With 7 rings, D-pad Down to "Add ring" and check the footer. | Footer A prompt reads "Add ring". | AC2 |
| 4 | Press A on "Add ring" (the 8th ring). | Ring 8 appears and is selected. "Add ring" disappears. Focus is on the Ring 8 tab, not on an empty spot. | AC1, AC6 |
| 5 | At 8 rings, look at the tab column. | Exactly 8 ring tabs, nothing below Ring 8 (no note, no placeholder). | AC1 |
| 6 | D-pad Down repeatedly from Ring 8. | Focus stays on Ring 8. It never lands on a blank or greyed tab. | AC3 |
| 7 | At 8 rings, focus each tab in turn and read the footer A prompt. | A prompt reads "Select" and is enabled on every tab. "Add ring" never appears in the footer. | AC4 |
| 8 | Press A on a few tabs at 8 rings. | Each press selects that ring. No ring is created, no error. | AC3 |
| 9 | With the mouse, click the area just below Ring 8 in the tab column. | Nothing happens (no hidden tab to click). | AC1 |
| 10 | At 8 rings, close the editor, then run `/cc ring new`. | Chat prints "You already have 8 rings." and no ring is created. | AC8 |
| 11 | Reopen the editor at 8 rings. Select a ring and use the editor's Delete (confirm if asked). | Ring count drops to 7. "Add ring" returns as the last tab. Focus is on a shown tab. | AC7 |
| 12 | Press A on "Add ring" to get back to 8 rings. | Same as step 4: tab hides, focus on the new ring. | AC6 |
| 13 | With the editor open at 8 rings, run `/cc ring <id> delete` for one ring (use the ID shown on a tab). | Editor updates live: 7 ring tabs plus "Add ring". Focus stays on a shown tab. | AC7 |
| 14 | With the editor open at 7 rings, run `/cc ring new`. | The 8th ring appears and "Add ring" hides. If focus was on "Add ring", it moves to a shown tab (the new ring). | AC6 |
| 15 | At 8 rings with focus on Ring 8, run `/cc ring <id> delete` for Ring 8. | Focus moves to a valid tab (Ring 7 or "Add ring"), never a hidden one. | AC7 |
| 16 | Get to 8 rings, `/reload`, and open the editor. | Opens with 8 tabs and no "Add ring". | AC1 |
| 17 | Relog with 8 rings and open the editor. | Same as step 16. | AC1 |
| 18 | Throughout all steps, watch chat and the screen. | No Lua errors, no "Interface action failed", no ADDON_ACTION_BLOCKED. | all |

## Results (in game, 2026-11-27): PASS

Run by the user on v0.7.1. All 18 steps passed.
