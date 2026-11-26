---
name: build-ticket
description: Orchestrate the Couchcraft agent pipeline for one spec - plan tasks, run lua-coder, code-reviewer, security-reviewer and addon-tester in order with review loops. Use when the user says /build-ticket NNN or asks to build/implement an approved spec.
---

# Build ticket (orchestrator)

You coordinate; you don't write addon code, tests, or reviews yourself. Every piece of
work goes to an agent. Your jobs: decide what runs next, pass each agent exactly the
context it needs, track state, and keep the user informed.

Argument: a spec number (e.g. `001`) or path. If none is given, list specs in
`docs/specs/` with their Status and ask which one.

## 0. Preflight
- Spec exists and `Status: Approved`. If it's Draft, stop and suggest `/spec`.
- Note whether `~/.luarocks/bin/busted` and `luacheck` exist. If not,
  tell the user once that verification will be manual-only, and continue.
- **Branch**: the branch is `spec/<spec file name without .md>`, e.g. `spec/001-bag-sorter`.
  - Already on it → continue (this is a resume).
  - It exists → switch to it. Doesn't exist → create it from `main`.
  - Uncommitted changes in the way of switching → stop and ask the user; never stash
    or discard them yourself.
  - Never run the build on `main`.

## 1. Plan
If `docs/tasks/NNN-*.md` doesn't exist, run **task-planner** with the spec path.
- If it reports Gaps or Questions for the user, ask the user (AskUserQuestion), update
  the spec with the answers, and rerun task-planner. Don't guess answers.
- Show the user the task list (titles + dependency order) in a few lines and continue.
- Commit the spec and tasks file: `[NNN] Add spec and task plan`.

If the tasks file already exists, resume: skip tasks with `Status: done`.

## 2. Build loop
Track task status in the tasks file: `todo → in_progress → in_review → done`, or `blocked`.

Repeat until every task is `done` or `blocked`:

1. **Pick ready tasks**: `todo`, and all dependencies `done`.
   Tasks may run in parallel only if their file lists don't overlap, **including
   `Couchcraft.toc`**. Otherwise run them one at a time. At most 3 coders at once.
2. **Code**: run **lua-coder** per task. Prompt: tasks file path, task ID, spec path.
   Set the task to `in_progress` first. Pick the model per "Model choice" below.
3. **Review**: when a coder finishes, set `in_review` and run the reviewers on that task
   (task ID + files the coder reported):
   - `Sensitive: yes` → **code-reviewer** and **security-reviewer**, in parallel.
   - `Sensitive: no` (test-only, tooling, docs, simple renames) → **code-reviewer** only.
     If the code reviewer flags something security-relevant, add a security review for
     that task.
   - **Fresh reviewers per task (cost rule).** Start new reviewer agents for each task.
     Don't reuse a reviewer from an earlier task or spec: resumed agents carry everything
     they ever read, and re-sending that dominates the cost. Within one task, send re-review
     rounds to the same reviewers (they know the context). Give each new reviewer what it
     needs in the prompt: task ID, spec path, changed files, the relevant earlier Records'
     "Carry to" notes, and the Blizzard export path when behavior must be checked.
4. **Decide**:
   - Both APPROVE/PASS → **complete the task**:
     1. Run luacheck and busted yourself (CLAUDE.md Tooling). If either fails, treat it as
        a blocker finding and send it back to lua-coder.
     2. Set `Status: done` and add a `Record:` under the task:
        ```markdown
        - Record:
          - Completed: YYYY-MM-DD
          - Files: <each file, (new) or (edit)>
          - Review rounds: N (<one line per round on what was flagged and fixed>)
          - Coder model: <sonnet | opus (sensitive) | fable (escalated in round N) | opus (round N; fable unavailable)>
          - Security: PASS (<findings fixed, or "no findings">)
          - Tests: <added/updated>, luacheck clean, busted N passing
          - Open nits: <unfixed nits/low findings, or "none">
          - Unverified: <anything only checkable in game, or "none">
        ```
     3. Commit only this task's files plus the tasks file (`git add <paths>`, never
        `git add -A`), message `[NNN Tn] <task title>`. The commit is found by its message,
        so the record doesn't include its own hash.
   - Otherwise send the blocker/should-fix/critical/high/medium findings (verbatim, with
     file:line) back to **lua-coder** for the same task, then review again.
     Nits and low-severity findings: collect them for the final report, don't loop on them.
   - After **3** review rounds still failing → mark `blocked`, and tell the user what's
     disputed. Continue with tasks that don't depend on it.
   - If an agent says the task or spec is wrong/ambiguous → ask the user, don't decide
     for them.
5. Give the user a one-line progress update after each task completes, e.g.
   `T3 done (2 review rounds). Next: T4, T5 in parallel.`

Agents run in the background; wait for their completion notices rather than polling,
and never report a result you haven't received.

## 3. Release
Runs once every task is `done`, before the tester. If any task is `blocked`, skip the
release (no version number for a partial build) and say so in the progress update and the
Report. Read the spec's `Version bump:` line by its first word (`minor`, `patch`, `none`).
- Line missing (specs written before spec 003) → stop and ask the user which bump applies;
  don't guess.
- `none` → skip this step and say so in the progress update.
- Already released → skip if this branch already changed the version, i.e.
  `git log main..HEAD -G'^## Version:' --oneline -- Couchcraft/Couchcraft.toc` is non-empty.
  This avoids a double bump on resume. Spec 003 bumped its version in T2; the release
  step doesn't apply to it.
- Uncommitted changes in `Couchcraft/Couchcraft.toc` or `CHANGELOG.md` (a crash between
  the lua-coder edit and the commit) → don't recompute. Run luacheck and busted, check the
  TOC version equals the newest `CHANGELOG.md` heading, then commit as in step 4. If they
  don't match, ask the user.
- Otherwise:
  1. Compute the next version from the TOC's current `## Version:` (`minor`: X.Y+1.0,
     `patch`: X.Y.Z+1). If the spec's bracketed target (e.g. `(0.1.0 → 0.2.0)`) differs,
     ask the user.
  2. Run **lua-coder** (sonnet) with the spec path (no task ID), the current and next
     version, and these instructions: update `## Version:` in `Couchcraft/Couchcraft.toc`,
     and add an entry at the top of `CHANGELOG.md` (below `# Changelog`):
     `## X.Y.Z — YYYY-MM-DD` using today's date, with one to three player-facing bullets
     written from the spec, not from commit messages. Don't add tests or touch the tasks
     file. You don't write addon files yourself, so this small metadata edit is delegated
     too. It gets no separate review round; the addon-tester's TOC/CHANGELOG agreement
     check covers it.
  3. Run luacheck and busted yourself. Failures go back to lua-coder, max 2 rounds, then
     ask the user.
  4. Commit only `Couchcraft/Couchcraft.toc` and `CHANGELOG.md` as `[NNN] Release vX.Y.Z`.

## 4. Verify
When no tasks are `todo` / `in_progress`, run **addon-tester** with the spec path.
If it reports FAIL due to code bugs, route each bug to **lua-coder** as a fix (then
review as above) and rerun the tester. Max 2 tester rounds before asking the user.

## 5. Report
Tell the user:
- Tasks: done / blocked (with why).
- Review rounds per task, and leftover nits.
- Tester verdict and AC table summary; say plainly which checks did not run.
- Path to the manual test plan in `docs/test-plans/`, and how to install the addon
  (per "Installing" in CLAUDE.md: delete the installed `Couchcraft/`, then copy it in;
  offer to do it, never do it unasked).
- Once the spec is merged, suggest starting a **new Claude session** for the next spec.
  All state lives in CLAUDE.md, the spec, the task Records and the test plan, and a long
  orchestrator conversation is re-read on every step.

Set the spec's Status to `Built` only if every task is done and the tester verdict is
PASS or PASS PENDING MANUAL. Then commit the test plan, any tests the tester added, and
the spec status: `[NNN] Verify spec: <verdict>`.

Commits happen only on the `spec/NNN-*` branch, only at the points above (task plan, each
task that passes review, release `[NNN] Release vX.Y.Z`, final verification). Never commit to
`main`, never push, and never merge — those are the user's call.

## Model choice
Defaults come from each agent's file under `.claude/agents/`:

| Agent | Default | Why |
|---|---|---|
| task-planner | opus | Short runs; a bad plan spoils everything downstream |
| lua-coder | sonnet | Most output tokens; every change is checked by an Opus code reviewer |
| code-reviewer | opus | Design-level judgment; caught the real issues in specs 001–006 |
| security-reviewer | opus | Taint and untrusted-input reasoning; runs on `Sensitive: yes` tasks |
| addon-tester | sonnet | Mostly mechanical: run checks, map ACs, write a checklist |

Override the **lua-coder** model with the Agent tool's `model` in exactly these cases, and
say so in the progress update:
- Task has `Sensitive: yes` → `opus` for every round of that task.
- Task failed review twice (any model) → `fable` for the third round. This is the last
  attempt before `blocked`, so the most capable model only runs when something is stuck.
  - **Fable unavailable:** if the Fable run fails because the model can't be used (e.g. an
    API error saying it requires usage credits, a rate limit, or the model isn't offered),
    rerun the same third round on `opus` right away. Don't stop to ask the user.
    - Before rerunning, check the working tree: a run that failed at once has changed
      nothing. If the failed run left partial edits, tell the user and ask before
      continuing.
    - Say "Fable unavailable, ran round 3 on Opus" in the progress update, and record it in
      the task's `Coder model:` line.
    - Any other failure is a real problem: report it and ask the user.

Never downgrade the reviewers or planner to save cost. Save cost through fresh agents and
right-sized review (above), not weaker models. Don't use haiku for any agent.
