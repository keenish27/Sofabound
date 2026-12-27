---
paths:
  - "Sofabound/**/*.lua"
---

# Reusing and tidying add-on code

## Where shared code lives
- `Core.lua`: events, combat, slash commands, chat and red error messages, secret checks, guarded API calls
- `Util.lua`: small pure helpers, such as Blizzard text with a fallback
- `ControllerUI.lua`, `WindowParts.lua`, `WindowKeys.lua`, `WindowFocus.lua`, `ScrollList.lua`,
  `ChoiceBox.lua`: parts for our own windows; `OwnWindows.lua` lists those windows
- `AHShared.lua`: Auction House checks. `RingMacros.lua`: reading macros

## Rules
1. **Reuse first.** Before writing a helper, search the files above and the module that owns the job. If a
   second file needs the same code, share it instead of copying it. Don't share code that only looks alike:
   it must mean the same thing and change for the same reason.
2. **Tidy only what you touch.** When you change code that has its own copy of a shared helper, switch it to
   the shared one. Leave other files alone, and name any copies you saw in your report.
3. **Move first, then change.** If a feature needs a big move or split, make that its own task with no
   behavior change, then build the feature on top.

**Safety comes first.** Before replacing a copy, check that it behaves the same, including for nil and
secret values. Read its comments, its section of `docs/client-facts.md` and any check in
`tests/static_spec.lua` that names the file. Some copies are deliberate: if there's a reason, leave it.

## Bigger tidy-ups waiting for the right spec
When a spec touches one of these, suggest it to the user as that spec's first task. Delete the entry once done.
- **Ring macros:** move the code that creates, updates and deletes them out of `Rings.lua`, before the next
  feature that changes it. Mistakes could affect players' macros, so it needs its own in-game test.
- **Ring editor renaming:** make it a mode like the editor's others, with the next spec that changes the
  editor's modes or renaming.
