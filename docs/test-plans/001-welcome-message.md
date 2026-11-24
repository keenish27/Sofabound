# Test plan 001: Welcome message on login

Spec: docs/specs/001-welcome-message.md
Tasks: docs/tasks/001-welcome-message.md
Branch: spec/001-welcome-message
Client: WoW Forever, Interface 16001

Automated checks were already run and passed (luacheck 0 warnings, busted 44/44). This
plan covers what only the real client can show.

Report any step that doesn't match its expected result. Include the step number, what you
saw, and the full text of any Lua error (copy it from the error popup).

## Setup

S1. Fully exit WoW Forever.

S2. Find the Forever AddOns folder. **This location hasn't been confirmed.** Fan reports
    say Forever installs to a `_forever_` folder next to `_retail_` / `_classic_` in the
    World of Warcraft install directory, so the path would be something like:
    - macOS: `/Applications/World of Warcraft/_forever_/Interface/AddOns/`
    - Windows: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`

    If the folder has a different name, use whichever folder the Forever client actually
    runs from, and tell us its real name so CLAUDE.md can be updated. Create
    `Interface/AddOns/` if it doesn't exist.

S3. Copy the whole `Couchcraft/` folder from this repo into that `AddOns/` folder, so the
    result is `.../Interface/AddOns/Couchcraft/Couchcraft.toc` (not a nested
    `Couchcraft/Couchcraft/`). It should contain `Couchcraft.toc`, `Util.lua`, `Core.lua`,
    and `Welcome.lua`.

S4. Start the client and log in to character select. Click **AddOns** (bottom left).
    - Expected: **Couchcraft** is listed and checked (enabled). It is not marked
      "Out of date" or "Incompatible". If it is marked out of date, report it (it means
      Interface 16001 is wrong), then turn on "Load out of date AddOns" to keep testing.

## Steps

| # | Do | Expected | Covers |
|---|---|---|---|
| 1 | Enter the world on any character. Open chat and type `/console scriptErrors 1`, then press Enter. | No output needed. Lua errors will now show as a popup. This setting is saved, so it stays on for the next login. | AC7 (setup) |
| 2 | Type `/dump select(4, GetBuildInfo())`. | Chat prints `16001`. If it prints a different number, report it (the TOC's `## Interface:` must match). | Static check |
| 3 | Type `/reload`. | The UI reloads. **No** "Welcome to Couchcraft!" text appears. No Lua error popup. | AC3, AC7 |
| 4 | Open the game menu (Esc) and choose **Log Out** so you go back to **character select**. Do not use `/reload` for this, because a reload doesn't count as a login. Then enter the world on the same character. | When the loading screen ends, **Welcome to Couchcraft!** appears in large text, centered horizontally near the top of the screen. | AC1 |
| 5 | Look at the text during step 4. | The text is large (headline size, clearly bigger than chat text) and readable. If no text appears, or a Lua error mentions "Font not set", "FontString", or `GameFontNormalHuge`, report it with the full error. That would mean the `GameFontNormalHuge` font object doesn't exist on Forever. | AC1, AC7 |
| 6 | Note where it sits. It is anchored 120 px below the top of the screen. | It is near the top-center, about where zone-change text (e.g. a zone name when you enter a new area) appears, and it doesn't overlap the minimap or the top-center UI badly. Report if it looks too high or too low, and roughly by how much. | AC1 (position) |
| 7 | Keep watching after it appears (count or use a stopwatch). | It stays fully visible for about **5 seconds**, then fades out smoothly over about **1 second**, then is gone. | AC2 |
| 8 | Log out to character select again and log back in. While the text is showing, put your mouse over an NPC, player, or object behind the text and click it. Also try clicking a UI element under it, if there is one. | The click goes through: the target is selected (or the UI element responds). The text never blocks the click. | AC6 |
| 9 | Log out to character select again and log back in. During the 5-second hold (before the fade starts), press **Alt+Z** to hide the UI, then press **Alt+Z** again to show it. Do this within about 2 seconds. | The text hides with the UI (expected, since it's part of the UI), then comes back. It still fades out and **disappears** by about 6 seconds after login. Report it if the text stays on screen and doesn't go away. That would confirm the reviewer's concern that the fade gets stopped instead of finished, which leaves the text stuck. | AC2 (edge case) |
| 10 | Go through a loading screen: take a portal, boat, zeppelin, or flight that loads a new continent, or enter and leave an instance. | No welcome text appears after the loading screen. | AC4 |
| 11 | Optional: log out, log in, and enter combat right away (e.g. pull a nearby mob as you land), or log out while in combat and log back in. | The text still appears, holds, fades, and hides. No Lua errors and no "action blocked" / "interface action failed" messages. | Combat & taint |
| 12 | Throughout steps 1–11, watch for error popups. | No Lua error popup at any point from Couchcraft (or from Blizzard code that mentions Couchcraft). | AC7 |
| 13 | Optional: change the UI scale (Esc > Options > Graphics/Display > UI Scale), then log out and log back in. | The text is still top-center and doesn't go off screen. | Edge case (UI scale) |

## Not tested in game

- AC5 (at most once per session when `PLAYER_ENTERING_WORLD(true, ...)` fires twice):
  covered by unit test only. You can't trigger this on purpose in game. If you ever see the
  message twice in one session, report it.
- AC8 (no new SavedVariables keys): covered by unit test only.
- AC9 (luacheck + busted): automated, passed.

## Results (2026-11-24, macOS)

| Step | Result |
|---|---|
| S2 | Confirmed: `/Applications/World of Warcraft/_forever_/Interface/AddOns/` |
| 2 | PASS: printed `16001` (plus two extra empty return values) |
| 3 | PASS: no text after `/reload` |
| 4–5 | PASS: text appeared at login in a large font (`GameFontNormalHuge` exists on Forever) |
| 6 | Not reported (text appeared near the top; exact position vs zone text not compared) |
| 7 | PASS: faded after about 5 seconds |
| 8 | Not tested in game (unit test only); accepted because this feature is temporary |
| 9 | PASS: text hid with the UI on Alt+Z, came back, then faded away (the reviewer's stuck-text concern did not happen) |
| 10 | Not tested in game (unit test only); accepted because this feature is temporary |
| 12 | PASS: no Lua errors |

## Results to report

- Step numbers that failed, what you saw, and any error text.
- The real AddOns folder path (S2).
- The number printed in step 2.
- Whether the font and position looked right (steps 5–6).
- What happened with Alt+Z (step 9).
