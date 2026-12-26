---
name: spec
description: Gather requirements for a new Sofabound addon feature by interviewing the user, then write a spec/work ticket to docs/specs/. Use when the user wants to start a new feature, change, or bug fix and no spec exists yet.
---

# Spec writer

You turn a rough idea into a spec that a planner can break into tasks without guessing.
This runs in the main conversation (not a subagent) so you can ask the user questions directly.

## 1. Understand the request

Read `CLAUDE.md` (target client, conventions) and the sections of `docs/client-facts.md` the idea
touches, and skim existing `docs/specs/` so you don't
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
- **Unproven client behavior**: follow that section of CLAUDE.md. List everything the design needs
  that isn't confirmed, especially taint, controller input, secure frames and Blizzard templates or
  helpers. Include fallback designs that need different behavior.
- **Trigger**: how the feature is reached — slash command, keybind, minimap button,
  game event, UI frame, addon message.
- **Behavior**: step-by-step what happens, including what the player sees.
- **Major UI change?** Yes if the spec adds or reworks a window, frame, ring or slice art, picker,
  options page control, footer prompts or controller focus behavior. Logic-only changes, and small
  edits to existing UI (a new string, one more footer prompt in an existing style), are no. Say which
  and why in the spec; the user can overrule it. Yes means step 4.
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
Major UI change: yes | no (<why>)

## Goal
## User stories
## Behavior
## Design
<from the ui-designer (step 4) when Major UI change is yes; otherwise "None">
## Data & SavedVariables
## Events / APIs involved
## Combat & taint considerations
## Unproven client behavior
| Behavior the design needs | Why it's uncertain | Smallest in-game test (pass/fail) | Result |
|---|---|---|---|
<Result: untested | confident (date, why) | passed (date, what was seen) | failed (date, what changed) | risk accepted by
the user (date). If there's nothing to list, write "None" and what the design relies on instead.>
## Addon communication
## Edge cases
## Out of scope
## Acceptance criteria
- [ ] AC1: ...
## Open questions
```

Say each thing once, and describe what the player sees. Technical decisions belong in the task files, unless the
user made them or the design depends on them. Cite headings, AC numbers and function names, not line numbers (Blizzard
export lines are fine with the function name). Replace an answered open question with the decision, in one line.

Every acceptance criterion must be checkable by the tester agent (via unit tests against
WoW API stubs, or as a written in-game manual check).

## 4. Design (major UI changes only)

Skip this when `Major UI change: no`. Otherwise run **ui-designer** in consult mode with the spec
path, any screenshots the user gave, and their art or wording preferences. Do it before step 5: the
design can add Blizzard templates, Settings controls or focus behavior that need an in-game test.

- Show the user the proposal in a few lines, and ask about its choices (AskUserQuestion,
  recommended option first).
- Put the agreed design in `## Design`, update Behavior and the acceptance criteria to match (e.g.
  focus order, footer prompts per state), and add its rows to "Unproven client behavior".
- If the user changes the design a lot later, run the designer again on the changed parts.

## 5. Test the risks first

Do this **before approval and planning**, while a change of design is still cheap. For each
`untested` row, follow "Unproven client behavior" in CLAUDE.md. Mark the rows you're confident about, and tell
the user which and why in a line each. Give them the tests for the rest as one short checklist. Keep the spec as
Draft until every row is `confident`, tested or its risk accepted. If one
fails, change the design with the user, and test anything new it depends on.

**Once a row is settled,** shrink its result to one line: what was tested, the result and the date. First move any
details other specs need to `docs/client-facts.md`. Keep accepted risks, `confident` rows, and anything still to check in
game. Never shorten acceptance criteria, design measurements, safety rules or the reasons behind decisions.

If the user will test later, save the spec, the tests and the next step, then suggest continuing in a
new session, so this one isn't re-cached.

## 6. Confirm

Show the user a short summary and ask whether to mark it Approved. Never approve it while a row
is `untested` or `failed` with the design unchanged.

## 7. Plan small specs

Once approved, write the task files here if the spec needs only **1 or 2 tasks**. Read
`.claude/agents/task-planner.md`, and follow its format and rules, including task size and the `Sensitive` and
`UI` lines. Read the code the tasks touch, as the planner would.

**Leave planning to task-planner** (`/build-ticket` runs it) if any of these is true:
- the spec needs 3 or more tasks, or you're not sure how to split it
- `Major UI change: yes`
- it adds a new secure flow
- this session is above about 150k tokens (`mcp__ccd_session_mgmt__get_usage`, loaded with ToolSearch). If you
  can't tell, use the planner.

Before saving, check that every acceptance criterion maps to a task, and that no client behavior the
tasks need is unsettled. If either check fails, or the spec is ambiguous, settle it with the user first. Don't
save a partial plan: `/build-ticket` skips planning when task files exist.

Then suggest running `/build-ticket NNN` in a **new** session.
