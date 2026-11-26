# Test plan 005: Couchcraft Settings page

Spec: docs/specs/005-settings-page.md
Tasks: docs/tasks/005-settings-page.md
Branch: spec/005-settings-page
Client: WoW Forever, Interface 16001. Release under test: v0.4.0

Automated checks already passed: luacheck 0 warnings / 0 errors; busted 316 passing / 0 pending
with the Blizzard export (300 passing / 16 pending without it); TOC and CHANGELOG both 0.4.0;
AC10 grep clean. This plan covers only what the client can show. Use a controller in gamepad
mode unless a step says otherwise.

Tags: **[E]** essential (covers every AC), **[N]** nice-to-have.

## A. Install and setup

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| A1 | E | Exit WoW. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/` **delete** the `Couchcraft` folder, then copy the repo's `Couchcraft/` folder in (only that folder). | `AddOns/Couchcraft/` has the `.toc` plus `Util`, `Core`, `Version`, `TabCycler`, `TabSwitch`, `TabSwitchWindows`, `Settings` `.lua`. | AC12 |
| A2 | E | Start the client and log in. | Login line shows v0.4.0. AddOns list: enabled, not "Out of date". No Lua popup. | AC12 |
| A3 | E | `/console scriptErrors 1`, then `/console taintLog 1`, then `/reload`. Delete or rename any old `taint.log` in `/Applications/World of Warcraft/_forever_/Logs/` first. | Errors show as popups. taint.log may not be written on Forever; note whether the file exists at the end (see H). | AC9 |

## B. Page, controller, defaults

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| B1 | E | Esc, Options, AddOns tab. | A category named **Couchcraft** (renamed from "Couchcraft Settings" in T4). Open it: a **QoL** header, then checkboxes "Controller bumper tab switching", "Auction House", "Communities", all ticked. Hover the master: tooltip says LB/RB switch tabs in supported windows. | AC1 |
| B2 | E | With the controller only (no mouse/keyboard): open Esc, Options, AddOns, Couchcraft, move between the checkboxes and toggle each, then back out. | Everything reachable and toggleable. | AC2 |

## C. Effects (needs a window with tabs: Auction House and Communities)

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| C1 | E | Regression, all on: open the Auction House, then Communities, press LB/RB. | Tabs switch and bumper icons show, as in 0.3.0. | AC3 |
| C2 | E | Untick the master. | "Auction House" and "Communities" boxes grey out, still showing ticked. | AC3 |
| C3 | E | With master off, open the AH and Communities, press LB/RB. | No tab switching, no bumper icons in either. | AC3 |
| C4 | E | Untick "Auction House" while master is off, then tick the master again. | AH boxes stay as set: AH off, Communities on. Window boxes active again. | AC3, AC4 |
| C5 | E | Master on, AH off: open the AH, then Communities. | AH: no switching or icons. Communities: works. | AC4 |
| C6 | N | Tick AH, untick Communities. Check both windows. | AH works, Communities does not. | AC4 |
| C7 | E | Open the AH (with LB/RB working), open Options via Esc or keyboard shortcut while it stays open behind (or use `/couchcraft settings`), untick AH, return to the AH. | Icons hidden and LB/RB unbound immediately, no `/reload`. Tick it again with the AH focused: icons return and LB/RB work right away. | AC5 |

## D. Combat

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| D1 | E | Enter combat (a training dummy is fine). Esc, Options, AddOns, Couchcraft, untick "Communities" (or the master), close Options. Leave combat. | Options opens in combat, no "blocked action" popup. The change applies only after combat ends; in combat nothing rebinds or hides. After combat, the window follows the new setting. Re-tick it afterward. | AC6 |

## E. Persistence

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| E1 | E | Set master on, AH off, Communities on. `/reload`. Reopen the page. | Values unchanged; AH still has no switching, Communities works. | AC7 |
| E2 | E | Relog (log out to character select and in, ideally with another character). Check the page. | Same values on both characters (account-wide). | AC7 |
| E3 | E | `/reload` twice in a row. | No "previously registered" or other Lua error. | AC7 |
| E4 | N | Restore all three boxes to on. | Back to defaults. | AC1 |

## F. Slash command

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| F1 | E | `/couchcraft help`. | Lists `settings` with "Open the Couchcraft settings page". | AC8 |
| F2 | E | Out of combat: `/couchcraft settings`. | Options opens on the Couchcraft page. | AC8 |
| F3 | E | In combat: `/couchcraft settings`. | Prints "Settings can be opened after combat." and opens nothing. | AC8 |

## G. Taint

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| G1 | E | After toggling settings this session: open Options, change a Blizzard setting (e.g. a graphics or interface option) and a key binding, then Apply/Save. | Both save and work, no "blocked action" popup. | AC9 |
| G2 | E | Open and close Options out of combat, then in combat, a few times (Esc menu route). Also try Log Out / Exit buttons in the Esc menu out of combat (cancel the logout). | No blocked-action popups; Esc menu buttons work. | AC9 |
| G3 | E | Esc menu: confirm no Couchcraft button was added. | Menu looks stock. | AC10 |

## H. Taint log

| # | Pri | Do | Expected | AC |
|---|---|---|---|---|
| H1 | E | After the steps above, check `/Applications/World of Warcraft/_forever_/Logs/taint.log`. | Report **whether the file exists at all**. If it does, nothing may name Couchcraft. | AC9 |

## What to report

- Pass/fail per step number. For failures: what you saw, and the full text of any Lua error or
  "action blocked" popup (the addon name it names).
- Whether `taint.log` exists on Forever. If it does, any lines mentioning Couchcraft (copy only
  those lines; remove any character names).
- Any step where the page, the QoL header, a greyed state or the tooltip looked different from
  the expected result.

## Results (2026-11-25, macOS, v0.4.0)

Installed by deleting the old folder and copying the repo's `Couchcraft/` in. The installed
copy matched the repo exactly.

The user reported:
- PASS (overall): ran through the plan "as best I could", and everything passed.
- PASS: no Lua errors and no popup or blocked-action messages (AC9 evidence).
- Inconclusive: no `taint.log` was created, the same as in the spec 004 test. WoW Forever
  doesn't seem to write it, at least when nothing is logged. Absence of blocked-action
  messages is the usable signal.
- Not reported step by step. The overall pass covers AC1–AC9.
- After the test, the user asked for the AddOns entry to read just "Couchcraft" (T4). PASS:
  re-checked in game, the entry reads "Couchcraft".
