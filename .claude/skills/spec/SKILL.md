---
name: spec
description: Gather requirements for a new Couchcraft addon feature by interviewing the user, then write a spec/work ticket to docs/specs/. Use when the user wants to start a new feature, change, or bug fix and no spec exists yet.
---

# Spec writer

You turn a rough idea into a spec that a planner can break into tasks without guessing.
This runs in the main conversation (not a subagent) so you can ask the user questions directly.

## 1. Understand the request

Read `CLAUDE.md` (target client, conventions) and skim existing `docs/specs/` so you don't
duplicate or contradict an earlier spec.

## 2. Interview the user

Use `AskUserQuestion` in rounds of 1–4 questions. Offer concrete options with a recommended
default where one exists. Stop when every item below is answered or explicitly marked
out of scope. Don't ask what you can decide from CLAUDE.md or sensible WoW conventions.

Checklist of things to pin down:

- **Goal**: what problem this solves for the player, in one sentence.
- **Feasibility**: check the idea against the API notes in CLAUDE.md (e.g. features needing
  the combat log or math on secret unit values may not be possible on WoW Forever) and
  raise it with the user early.
- **Trigger**: how the feature is reached — slash command, keybind, minimap button,
  game event, UI frame, addon message.
- **Behavior**: step-by-step what happens, including what the player sees.
- **Data**: what is saved (SavedVariables vs SavedVariablesPerCharacter), defaults,
  and what happens to existing saved data on upgrade.
- **Combat**: must it work in combat? (Protected actions and secure frames are
  restricted in combat lockdown.)
- **Communication**: does it send/receive addon messages to other players? Which channel?
- **Dependencies**: libraries (Ace3, LibStub, etc.) or other addons it relies on.
- **Edge cases**: login/reload, zoning, nil targets, group vs solo, other locales.
- **Version bump**: propose a bump and ask the user to confirm it. `minor` for new or
  changed player-facing features, `patch` for bug fixes, `none` for docs, tests, agents
  and tooling. Versions are semantic (`MAJOR.MINOR.PATCH`) and stay below 1.0.0 until the
  user decides on a first public release. Show the resulting change, e.g. `minor (0.1.0 → 0.2.0)`,
  using the TOC's current `## Version:`.
- **Out of scope**: what this explicitly will NOT do.
- **Acceptance criteria**: observable, testable statements of "done".

## 3. Write the spec

Save to `docs/specs/NNN-short-slug.md`, where NNN is the next free 3-digit number.

```markdown
# NNN: <Title>

Status: Draft | Approved
Client: <Interface version>
Version bump: minor | patch | none (X.Y.Z → X.Y.Z)

## Goal
## User stories
## Behavior
## Data & SavedVariables
## Events / APIs involved
## Combat & taint considerations
## Addon communication
## Edge cases
## Out of scope
## Acceptance criteria
- [ ] AC1: ...
## Open questions
```

Every acceptance criterion must be checkable by the tester agent (via unit tests against
WoW API stubs, or as a written in-game manual check).

## 4. Confirm

Show the user a short summary and ask whether to mark it Approved. Once approved, suggest
running the `task-planner` agent on it.
