---
paths:
  - "tests/**"
---

# Tests and stubs

`tests/wow_stubs.lua` fakes the client; `wow.LoadAddon()` loads files in TOC order and
`wow.FireEvent(...)` drives events.

Tests that need Blizzard's real gamepad components load them at test time from the local
Blizzard UI export (`wow.InstallGamepadUI()`). The folder comes from `SOFABOUND_BLIZZARD_UI`
or defaults to the standard install path in `CLAUDE.md`. Without the export those tests show as
**pending**, not failed. A task only counts as verified when busted runs with the
export and reports **0 pending**. Wrap only the tests that truly need the real components,
so pure-logic and "component missing" tests still run without it.
