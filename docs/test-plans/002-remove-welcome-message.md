# Test plan 002: Remove the welcome message

Spec: docs/specs/002-remove-welcome-message.md
Tasks: docs/tasks/002-remove-welcome-message.md
Branch: spec/002-remove-welcome-message
Client: WoW Forever, Interface 16001

Automated checks were already run and passed (luacheck 0 warnings / 0 errors, busted 36/36,
grep for `Welcome|PLAYER_ENTERING_WORLD` in `Couchcraft/` finds nothing). This plan covers
what only the real client can show.

Report any step that doesn't match its expected result. Include the step number, what you
saw, and the full text of any Lua error (copy it from the error popup).

## Setup

S1. Fully exit WoW Forever.

S2. Open `/Applications/World of Warcraft/_forever_/Interface/AddOns/`.

S3. **Replace** the installed addon. Do not copy over it. The installed `Couchcraft/` folder
    is from spec 001 and still has `Welcome.lua` and a TOC that lists it. Copying the new
    folder on top would leave `Welcome.lua` behind.
    1. Delete the whole `Couchcraft` folder from that `AddOns/` folder.
       (Alternative: delete `Welcome.lua` from it, then do step 2 anyway so the TOC is
       replaced.)
    2. Copy the repo's `Couchcraft/` folder into `AddOns/`.
    3. Check that `AddOns/Couchcraft/` now contains exactly `Couchcraft.toc`, `Util.lua`,
       and `Core.lua`, and **no** `Welcome.lua`. It must not be nested
       (`Couchcraft/Couchcraft/`).

S4. Start the client and go to character select. Click **AddOns** (bottom left).
    - Expected: **Couchcraft** is listed, enabled, and not marked "Out of date" or
      "Incompatible".

## Steps

| # | Do | Expected | Covers |
|---|---|---|---|
| 1 | Enter the world on any character. Type `/console scriptErrors 1` and press Enter. (Already saved from the 001 test; run it again to be sure.) | No output needed. Lua errors now show as a popup. | AC4 (setup) |
| 2 | Open the game menu (Esc), choose **Log Out** to go back to character select, then enter the world again. Do not use `/reload` for this, because a reload isn't a login. | When the loading screen ends, **no** "Welcome to Couchcraft!" text appears on screen, and chat has **no** line starting with `Couchcraft:`. No Lua error popup. | AC4 |
| 3 | Type `/reload`. | The UI reloads. No welcome text, no `Couchcraft:` chat line, no Lua error popup. | AC4 (reload) |
| 4 | Type `/couchcraft help`. | Chat shows `Couchcraft: Commands:` followed by `Couchcraft:   /couchcraft help - Show this list`. | AC5 |
| 5 | Throughout steps 1 to 4, watch for error popups. | No Lua error popup from Couchcraft (or from Blizzard code mentioning Couchcraft or `Welcome.lua`). An error mentioning `Welcome.lua` means the old file is still installed: redo S3. | AC4 |

## Not tested in game

- AC1, AC2, AC8: static checks (file list, TOC, grep, spec 001 Status line), passed.
- AC3: unit test `tests/core_spec.lua` "shows no welcome text and prints nothing on initial
  login", passed. Step 2 is its in-game counterpart.
- AC6, AC7: automated (stubs unchanged since `main`, stubs_spec passes; luacheck and busted
  clean).

## Results to report

- Step numbers that failed, what you saw, and any error text.
- The exact chat output of step 4.

## Results (2026-11-24, macOS)

Installed by deleting the old folder and copying the repo's `Couchcraft/` in. The installed
copy matched the repo exactly (`Couchcraft.toc`, `Util.lua`, `Core.lua`).

The user reported "things look good" for the in-game check: no welcome text or chat line
at login, `/couchcraft help` works, no Lua errors. Individual steps weren't reported
separately.
