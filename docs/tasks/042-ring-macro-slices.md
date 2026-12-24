# Tasks for 042: Macro slices in rings
Spec: docs/specs/042-ring-macro-slices.md

| Task | Title | Depends on | Sensitive | UI | Status |
|---|---|---|---|---|---|
| T1 | Read macros and save macro slices | none | yes | no | todo |
| T2 | Run macro slices by flick, and keep them current | T1 | yes | no | todo |
| T3 | Add the Macros tab, macro drops and the missing-macro look | T2 | yes | yes | todo |
| T4 | Describe macro slices in the README and What's New | T3 | no | no | todo |

Players can't add a macro slice until T3, so the addon works after every task.

## Shared decisions
### The RingMacros module
`Sofabound/RingMacros.lua` (`ns.RingMacros`, in the TOC right after `RingEmotes.lua`) is the only place that reads macros for slices.
- **`OpensRing(text)`** is pure: a plain, any-case search for `sofaboundring`. Nil, empty and non-string text give false. Every path that
  lists, adds or runs a macro slice uses it (Behavior 3).
- It reads `GetNumMacros` and `GetMacroInfo` at call time, under `pcall`, with secret values checked before they're compared. The list
  limits come from `Constants.MacroConsts`, else 120 account and 30 character. A missing API means no macros, never an error.

### IDs and resolving
- The ID is `<scope>:<name>`, split at the **first** colon, because names can hold colons. The name is kept exactly as the game gives it.
- An ID means the **first** macro in that list with exactly that name whose text doesn't open a ring. None: the macro is **missing**.

### Action value
What the `macro` attribute gets (spec, Events / APIs): the name if only one macro has it, in any case, over both lists with ring macros
included, and `tonumber(name)` is nil. Otherwise the current index. Nil when missing.
`string.lower` only handles ASCII, so replace each run of other bytes with one placeholder before comparing. A false match only means the
index is used, which is safe. A missed match could run the wrong macro.

### The snapshot
`EntryInfo` runs on every cooldown event, so RingMacros keeps a snapshot of both lists. `RingMacros.Reset()` drops it: on `UPDATE_MACROS`, and
before `AddEntry` and `RefreshActions` read. Never keep an empty snapshot, since macros may not be loaded yet. Read the icon fresh by
index, because a `#showtooltip` icon may change without an event, and scan again if the name at that index is no longer the same.

### What EntryInfo gives for a macro
- Always a table for a valid ID, because nil shows "Empty" in the editor. `name` is the plain name (for chat and sorting). `displayName` adds
  " (General)" or " (Character)" only when both lists have a **listed** macro of that name.
- Missing: the question-mark icon, the plain name, not known, not usable and `missing = true`. Greying goes by these flags, never by the icon.

### Use Slices With
`RingFlick` gets one small function for the option alone (`SofaboundDB.ringFlick` isn't false), used by the red text (T2) and the picker's note (T3).
`IsActive()` isn't it: that also needs rings to be on.

### Release and docs
The release step runs after every task and commits only the TOC and `CHANGELOG.md`, so no task edits those (T1 adds its TOC file line, not
the version). T4 therefore writes the 0.12.1 README section and notes while the TOC still says 0.12.0, and changes the one test that forbids it.

## Acceptance criteria map
| AC | Where |
|---|---|
| AC1, AC2, AC5, AC6 | T3 |
| AC3, AC11 | T1 |
| AC4 | T1 (listing), T2 (`AddEntry`), T3 (the tab) |
| AC7, AC8, AC10 | T2 |
| AC9 | T1 (resolving, ring and flyout look), T2 (what runs, combat), T3 (editor look) |
| AC12 | T2, then the in-game test |
| AC13 | T4 (README, What's New), release step (TOC, CHANGELOG: say macros need a flick) |
| AC14 | every task |

## Carry to test plan
- **First: M1, M2, M3 and M5**, with a `/reload` before each try and the Macro window not opened since. M5 is a macro with a unique name. Also flick one
  that needs its index (the same name in both lists, or a name like "123"). If they fail, the spec's "In-game test" finds the
  cause. If only M5 fails, always use the index.
- **Then M4:** in combat, try to edit, add and delete macros. Note what the game allows and what a flick to a macro slice then runs.
- After those: all nine tabs fit (AC1), the note fits in two lines with both settings (AC5), drops (AC6), a second tap's red text in and
  out of combat (AC8), and deleting, renaming and restoring a macro (AC9).
- Record M1-M5 in the spec, and what other specs need in `docs/client-facts.md`. D1 isn't tested: the note icon avoids it.

## Gaps
none (M1-M5 and D1 are accepted untested: user, 2026-12-24)

## Questions for the user
none
