---
name: build-ticket
description: Orchestrate the Sofabound agent pipeline for one spec - plan tasks, run lua-coder, code-reviewer, security-reviewer, ui-designer and addon-tester in order with review loops, using worker sessions for larger specs. Use when the user says /build-ticket NNN or asks to build/implement an approved spec.
---

# Build ticket

You don't write addon code, tests or reviews yourself. Every piece of work goes to an agent.

Arguments: a spec number (e.g. `024`) or path, and optionally `attended` (don't start other
sessions). If no spec is given, list the specs in `docs/specs/` with their Status and ask which one.

Read `.claude/workflow/sessions.md` first. It has the rules for the run file, resuming, handoffs,
Remote Control and usage limits. **Every role except the coordinator** also reads
`.claude/workflow/review-rules.md`, once step 2 starts.

**Which role are you?** If the user ran this skill, it depends on the number of tasks in the index, so decide
after step 1.
- **Solo (up to 3 tasks):** this session does every step itself, unattended, and starts no other sessions.
- **Coordinator (4 or more tasks):** do steps 0 and 1, then start workers. Once workers have
  started, you only do what "Coordinator" in `sessions.md` describes, and step 5.
- **Worker:** your prompt says so and gives you a token. Do step 2 for one or more tasks, and steps
  3 and 4 when they're due. If you need a decision from the user, set `needs-user`.
- **Attended:** this session does everything, with the same run file, whatever the number of tasks.

In steps 2–4, "ask the user" means: ask, if they're here. In an unattended run, set `needs-user`
with the question and stop, unless step 2 says other tasks can continue.

## 0. Preflight
- If `.run-state/current.md` shows an unfinished run, **resume it** if it's this spec. Otherwise stop
  and ask the user.
- Spec exists and `Status: Approved`. If it's Draft, stop and suggest `/spec`. A spec that's only
  partly built stays `Approved`. If it's `Built`, stop: in-game problems go to `/fix-results`.
- **Unproven client behavior:** every row in that section of the spec must be `passed`, `confident`,
  `risk accepted by the user`, or `failed` with the design changed. If not, stop and list the in-game
  tests needed. If the spec has no such section (specs up to 023), check the design against
  `docs/client-facts.md` yourself and ask the user about anything unproven.
- **Design:** if the spec says `Major UI change: yes`, its `## Design` section must be filled in
  (from ui-designer, `/spec` step 4). If it's missing or says "None", stop and suggest finishing it
  with `/spec`. Specs without a `Major UI change:` line (up to 030) skip this check; their tasks get a
  design review as `review-rules.md` says for items with no `UI` line.
- If `~/.luarocks/bin/busted`, `luacheck` or the Blizzard export is missing, tell the user. Tasks
  can't be verified without them, so don't start an unattended run. An attended run can continue if
  the user agrees, but its tasks can't be recorded as verified.
- **Branch**: the branch is `spec/<spec file name without .md>`, e.g. `spec/001-bag-sorter`.
  - Already on it → continue (this is a resume).
  - It exists → switch to it. Doesn't exist → create it from `main`.
  - **Any uncommitted changes, except this spec's own file and its task index and task files → stop and ask the user**, unless
    "Resuming" in `sessions.md` shows they belong to this run. Never stash or discard them yourself.
  - Never run the build on `main`.

## 1. Plan
`/spec` may have already written the task files for a small spec. If `docs/tasks/NNN-*.md` doesn't exist, run
**task-planner** with the spec path.
- If it reports Gaps or Questions for the user, ask the user (AskUserQuestion), update
  the spec with the answers, and rerun task-planner. Don't guess answers. If a gap is
  unproven client behavior, stop until it's `confident`, tested in game or its risk accepted.
- Show the user the task list (titles + dependency order) in a few lines.
- Commit the spec, task index and task files: `[NNN] Add spec and task plan`.

If the tasks already exist but aren't committed, check that each file the index lists is there, show the user
the task list, and commit them the same way. If one is missing, ask the user.

If the tasks already exist, read only the statuses, and skip those that are `done`. If the user has
settled a `blocked` or `needs-user` task (with an answer or an in-game result), save that in the
spec or task file, set the task back to `todo`, commit it as `[NNN Tn] Record decision`, and
continue. Start from its `wip/` branch only after comparing it with the current code. Never merge
it as is, and review the final change in full. Specs up to 023
keep every task, status and record in one file. Keep using that format for them, but find the
statuses with a search and give agents only their own task's section.

Before starting an unattended run, finish any planning questions, explain its limits, and ask about
the optional backup task ("Before starting" and "Optional backup task" in `sessions.md`). Write the
run file with `Status: ready`. Then:
- **Solo:** write a token and `Status: working`, and start step 2 now.
- **Coordinator:** if you ran an agent or anything in the background, ask the user to reply **go**, and
  start the first worker in that turn. If not, start it now.

## 2. Build loop
Track each task's status **only in the task index**: `todo → in_progress → in_review → done`, or
`blocked` or `needs-user`.

1. **Pick the next task:** the first that's `in_progress` or `in_review` (check the run file first),
   then the first `todo` whose dependencies are all `done`. Check usage before starting it.
2. **Build and review it:** set it to `in_progress`, then follow `review-rules.md`. Set it to
   `in_review` during reviews. Checkpoint the run file at each point `sessions.md` gives.
3. **Complete it** only when every review it needs has passed, with no must-fix or `risk` finding
   open, and `check.sh` exits 0. (In an attended run the user agreed to continue without the tools
   or the export, record exactly what wasn't checked.)
   1. Write its record in `docs/tasks/NNN-slug/Tn-record.md`, and set its status to `done` in the
      index. Copy each `Carry to` note that a later task needs into that task's file.
   2. Commit only this task's files, the record, the index and any task files with new notes
      (`git add <paths>`, never `git add -A`), message `[NNN Tn] <task title>`. The commit is found
      by its message, so the record doesn't include its own hash.
   3. Check that the checkout is clean, then update the run file. Give a one-line progress
      update, e.g. `T3 done (2 review rounds). Next: T4.`
4. **If it's `blocked` or `needs-user`:** follow "Set unfinished work aside" in `review-rules.md`. Then
   continue with tasks that don't depend on it. Set the **run** to `needs-user` only when no task can
   continue, or when the run can't safely go on.
5. **Hand off or continue:** follow "When to switch sessions" in `sessions.md`. Steps 3 and 4 count as
   one more item, but never hand off just for them.

Agents run in the background. Wait for their completion notices instead of polling, and never
report a result you haven't received. Don't set `handoff` while any agent is still running.

## 3. Release
Runs once every task is `done`, before the tester. If any task is `blocked`, skip the
release and step 4 (no version number for a partial build), then go to step 5.
Read the spec's `Version bump:` line by its first word (`minor`, `patch`, `none`).
- Line missing (specs written before spec 003) → stop and ask the user which bump applies;
  don't guess.
- `none` → skip this step and say so in the progress update.
- Already released → skip if this branch already changed the version, i.e.
  `git log main..HEAD -G'^## Version:' --oneline -- Sofabound/Sofabound.toc` is non-empty.
  This avoids a double bump on resume. Spec 003 bumped its version in T2; the release
  step doesn't apply to it.
- Uncommitted changes in `Sofabound/Sofabound.toc` or `CHANGELOG.md` (a crash between
  the lua-coder edit and the commit) → don't recompute. Run `.claude/scripts/check.sh`, check the
  TOC version equals the newest `CHANGELOG.md` heading, then commit as in step 4. If they
  don't match, ask the user.
- Otherwise:
  1. Compute the next version from the TOC's current `## Version:` (`minor`: X.Y+1.0,
     `patch`: X.Y.Z+1). If the spec's bracketed target (e.g. `(0.1.0 → 0.2.0)`) differs,
     ask the user.
  2. Run **lua-coder** (sonnet) with the spec path (no task ID), the current and next
     version, and these instructions: update `## Version:` in `Sofabound/Sofabound.toc`,
     and add an entry at the top of `CHANGELOG.md` (below `# Changelog`):
     `## X.Y.Z — YYYY-MM-DD` using today's date, with one to three player-facing bullets
     written from the spec, not from commit messages. Don't add tests or touch the tasks
     file. You don't write addon files yourself, so this small metadata edit is delegated
     too. It gets no separate review round; the addon-tester's TOC/CHANGELOG agreement
     check covers it.
  3. Run `.claude/scripts/check.sh` yourself. Failures go back to lua-coder, max 2 rounds, then
     ask the user.
  4. Commit only `Sofabound/Sofabound.toc` and `CHANGELOG.md` as `[NNN] Release vX.Y.Z`.

## 4. Verify
When no tasks are left to build and none is `blocked` or `needs-user`, run **addon-tester** with the
spec path. If it reports FAIL because of code bugs, send each one to **lua-coder** and follow
`review-rules.md`, then rerun the tester. Max 2 tester rounds before asking the user. Run
`check.sh` again if anything changed. Tests the tester adds don't need a separate review, but if it
changes anything else (apart from the test plan), review that.

Set the spec's Status to `Built` only if every task is done and the tester verdict is
PASS or PASS PENDING MANUAL. Then commit the test plan, any tests the tester added, and
the spec status: `[NNN] Verify spec: <verdict>`. Set the run to `done` and turn off any backup task.

If any task is still `blocked` or `needs-user`, skip steps 3 and 4, and leave the run as
`needs-user` and the spec as `Approved`.

## 5. Report
The coordinator reports, or the session doing the work in a solo, attended or backup run. Read only
what you need from the statuses, records and test plan. Tell the user:
- Tasks: done / blocked / needs-user (with why, and any `wip/` branch).
- Review rounds per task (and which had a design review), leftover nits, and any pattern conflicts
  the designer raised (Sofabound vs Blizzard) for the user to decide.
- Tester verdict and a short AC summary; say plainly which checks did not run.
- Path to the manual test plan in `docs/test-plans/`, and how to install the addon
  (per `.claude/workflow/installing.md`: delete the installed `Sofabound/`, then copy it in;
  offer to do it, never do it unasked).
- The plan's **Quick test** steps, written out in the report, with about how long they take.
- **Next:** do the Quick test (the full plan is optional), then send every result together in a **new session**, e.g.
  `/fix-results 024: A3 failed, the camera moved; B2 passed`.
- Links to any worker sessions, and anything that didn't work (Remote Control, handoffs, the backup task).
- Once the spec is merged, suggest a **new session** for the next spec.

Commits happen only on the `spec/NNN-*` branch, only at the points above (task plan, each
task that passes review, the status of a stopped task, release `[NNN] Release vX.Y.Z`, final
verification). The one exception is a stopped task's unfinished changes, which go on a `wip/NNN-*`
branch. Never commit to `main`, never push, and never merge — those are the user's call.
