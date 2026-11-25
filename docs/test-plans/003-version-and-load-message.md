# Test plan 003: Version number and load message

Spec: docs/specs/003-version-and-load-message.md
Tasks: docs/tasks/003-version-and-load-message.md
Branch: spec/003-version-and-load-message
Client: WoW Forever, Interface 16001

Automated checks already passed (luacheck 0 warnings / 0 errors, busted 52/52, TOC and
CHANGELOG both 0.2.0, no `0.2.0` in any Lua file). This plan covers what only the client shows.

Report any step that doesn't match. Include the step number, what you saw, and the full text
of any Lua error.

## Setup

S1. Fully exit WoW Forever.
S2. In `/Applications/World of Warcraft/_forever_/Interface/AddOns/`, delete the whole
    `Couchcraft` folder (it is the spec 002 version), then copy the repo's `Couchcraft/`
    folder in. Do not copy over the old one.
S3. Check `AddOns/Couchcraft/` contains `Couchcraft.toc`, `Util.lua`, `Core.lua`,
    `Version.lua`, and is not nested (`Couchcraft/Couchcraft/`).
S4. Start the client. At character select, click **AddOns**: Couchcraft is listed, enabled,
    not "Out of date", and shows version 0.2.0 if the list displays it.

## Steps

| # | Do | Expected | Covers |
|---|---|---|---|
| 1 | Enter the world. Run `/console scriptErrors 1`. | Lua errors will now show as a popup. | AC9 (setup) |
| 2 | Log out to character select, then log back in and watch chat as the loading screen ends. | Exactly one line: `Couchcraft v0.2.0 loaded.` The word "Couchcraft" is blue, and there is no `Couchcraft:` prefix. No error popup. If it says `vunknown`, `C_AddOns.GetAddOnMetadata` is missing on Forever: report this. | AC9 |
| 3 | Type `/reload`. | Nothing is printed. No error popup. | AC9 |
| 4 | Type `/couchcraft version`. | The same line: `Couchcraft v0.2.0 loaded.` (blue name, no prefix). | AC9 |
| 5 | Type `/couchcraft help`. | The list includes `version` with "Show the addon version". | AC9 |
| 6 | Walk through a loading screen (zone, or enter and leave an instance or a city). | Nothing is printed. | AC9 |
| 7 | Check for Lua errors across all steps. | No error popups. | AC9 |

## Results (2026-11-24, macOS)

Installed by deleting the old folder and copying the repo's `Couchcraft/` in. The installed
copy matched the repo exactly, with the TOC at 0.2.0.

The user reported:
- PASS: logging in shows the version line with v0.2.0. `C_AddOns.GetAddOnMetadata` works
  on Forever (no `vunknown`).
- PASS: `/couchcraft version` and `/couchcraft help` both work.
- PASS: `/reload` prints nothing.
- PASS: "Couchcraft" appears in blue as expected.
- PASS: no Lua errors.
- Not tested in game: zoning (covered by unit test).
