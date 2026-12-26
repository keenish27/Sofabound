---
name: fix-results
description: Record in-game test results for a Sofabound spec and fix the failures, unattended where possible, using a worker session for each issue when there are several. Use when the user says /fix-results NNN or reports in-game test results for a built spec.
---

# Fix in-game results

Arguments: a spec number and **all** the in-game results, and optionally `attended` (don't start
other sessions). For example:
`/fix-results 023: A3 failed, the camera moved; B2 passed; C1 gave an error`.
With only a spec number, resume that spec's unfinished run. If there isn't one, ask for the results.

**If every reported result passed** and `.run-state/current.md` is missing or `done`, you don't need the
workflow files: do steps 1 and 2, then "Nothing to fix" in step 3, and stop.

Otherwise read `.claude/workflow/sessions.md` first. It has the rules for the run file, resuming, handoffs,
Remote Control and usage limits. **Every role except the coordinator** also reads
`.claude/workflow/review-rules.md`, once step 4 starts.

**Which role are you?** If the user ran this skill, it depends on the number of issues in this run, so decide
after step 3. A group of related failures is one issue.
- **Solo (one issue):** this session does every step itself, unattended, and starts no other sessions. The
  session that finds the cause also gets it fixed.
- **Coordinator (two or more issues):** do steps 1–3, start one worker per issue, then do step 5.
  Don't investigate, run agents, or read whole specs, plans or code files.
- **Worker:** your prompt says so and gives you a token. Do step 4 for **one** issue, then hand off.
- **Attended:** this session does one issue, then suggests a new session for the next.

In an unattended run, don't wait for an answer during step 4. Set the issue to `needs-user`.

## 1. Preflight
- If `.run-state/current.md` shows an unfinished run, resume it if it's this spec's fix run.
  Otherwise stop and ask the user. When resuming, skip steps 2 and 3.
- The checkout must be clean. If it isn't, stop and ask. Never stash or discard changes.
- `~/.luarocks/bin/busted`, `luacheck` and the Blizzard export must be available. Without them, fixes
  can't be verified, so don't start fixing. Still save the results (step 2).
- **Branch:** if the spec's `spec/NNN-*` branch exists and isn't merged into `main`, use it.
  Otherwise use `fix/NNN-in-game-fixes`, or create it from `main`. If that branch already exists and
  is merged, add a number. Fixes for an unmerged spec must be built on its code. If another
  `fix/` branch has related work that isn't merged, or it's unclear which version was tested, ask.

## 2. Save the results
- Find the steps mentioned by searching the test plan. If a report is unclear, ask now, all at once:
  the step, what happened, the exact message, whether they were in combat, and whether they used
  `/reload`. Don't ask for anything that wouldn't change the fix.
- Add the results to the plan's `## Results` (create it if needed), with the date and the version or
  commit tested. Record what was **seen**, not a guess at the cause. Mark a step as passed only
  if the user said so. Steps they didn't mention stay untested. Leave out names and account details.

## 3. Plan the issues
- Number the failures `F1`, `F2` and so on, continuing from any earlier ones for this spec. **Group
  failures only if they probably share a cause or need the same code.** Otherwise keep them
  separate. List safety problems first (blocked actions, taint, combat, getting stuck), then
  failures that other steps depend on.
- For each issue, write `docs/tasks/NNN-slug/F1.md`:
  ```markdown
  # NNN F1: <the problem, in the player's words>
  - Test steps: <IDs>
  - Expected / seen: <from the plan and the user's report>
  - Spec: <sections and ACs, by heading and AC number>
  - Depends on: none | F#
  - Sensitive: yes | no (if unsure, yes)
  - UI: yes | no
  - Status: todo
  - Cause: <the worker fills this in, with the evidence>
  - Do / Tests / Read first: <the worker fills these in>
  ```
  **An issue's status is kept only in this file:** `todo`, `in_progress`, `in_review`, `fixed`
  (reviewed and tested here, **not yet confirmed in game**), `needs-user` or `blocked`. When the
  user reports that it passed in game, change `fixed` to `confirmed`. If it still fails, reopen it
  as `todo` with the new result.
- **Nothing to fix:** change the issues that passed from `fixed` to `confirmed`, commit the results as
  `[NNN] Record in-game results`, set any run file for this spec to `done`, report in a few lines (with
  any issues still `todo` from earlier), and stop.
- **Fix at most 5 issues per run.** Leave the rest as `todo`, and say so.
- Commit the results and issue files: `[NNN] Record in-game results`.
- In an unattended run, show the order, explain the limits, and ask about the optional backup task
  ("Before starting" and "Optional backup task" in `sessions.md`). In either mode, write the run file
  with `Status: ready`, and list this run's issues in it (`Issues: F1, F2`). Solo or attended: write a
  token and `Status: working`, and start the issue now. Coordinator: start the first worker now, but if
  anything ran in the background, ask for **go** first.

## 4. Fix one issue (worker, solo or attended)
Pick an `in_progress` or `in_review` issue first (check the run file), then the first `todo` issue
on this run's list whose dependencies are all `fixed` or `confirmed`. Check usage before starting.

1. Set it to `in_progress`. Find the cause by reading only what you need, in the code, the spec and the
   Blizzard export. Fill in `Cause`, `Do`, `Tests` and `Read first`. Cite functions, headings and the exact
   `describe`/`it` names of tests to change, not line numbers (Blizzard export lines are fine with the function
   name), and don't repeat the spec. Say what's proven and what's
   only likely. Set `Sensitive: yes` if it meets the rules in `.claude/agents/task-planner.md`, and `UI: yes` if
   the fix changes how something looks or reads (art, layout, strings, focus, footer prompts).
2. **Stop and set `needs-user` if:**
   - the cause or fix depends on unproven client behavior. Follow that section of CLAUDE.md, and
     unless you're confident by its rules, write the smallest in-game test in the issue file. **Never build a fix on a guess.** Don't
     install anything.
   - the fix would change what the spec says, accept a risk, or need a choice from the user. Give
     the options and recommend one.
   - you can't find the cause. Say what you ruled out, and what to look for in game.
3. Otherwise give it to **lua-coder** and follow `review-rules.md`. Where possible, add a test that
   fails without the fix. If the stubs can't show the problem, say so, and don't write a test
   that pretends to.
4. **Complete it** only when every review it needs has passed, with no must-fix or `risk` finding
   open, and `check.sh` exits 0:
   1. Write `docs/tasks/NNN-slug/F1-record.md`. Set the issue to `fixed`, and update the test plan
      with the steps to retest, including anything else the fix could affect. These steps
      are untested again, even if they passed before. Keep its Quick test up to date. If the fix corrects a fact in CLAUDE.md,
      `docs/client-facts.md` or the spec, update it, but never record
      something as confirmed in game unless the user saw it.
   2. Commit only this issue's files by name (never `git add -A`): `[NNN F1] <what was fixed>`.
   3. Check that the checkout is clean.
   - Don't change the version or `CHANGELOG.md`. If the release needs a change, put it in the record
     under `Carry to: release`.
5. If it's `blocked` or `needs-user`, follow "Set unfinished work aside" in `review-rules.md`. If only
   the issue file or test plan changed, commit those on the working branch. No `wip/` branch is needed.
   Continue only with issues that don't depend on it, in **new** sessions. If you can't separate
   the changes safely, set the **run** to `needs-user` and stop.
6. If another issue can be fixed, set `handoff`. If not, set the run to `done`, or to
   `needs-user` if anything on this run's list is waiting for the user, blocked, or waiting on one that is.
   Turn off any backup task.

After the user answers a `needs-user` question or tests something in game, they run `/fix-results
NNN` with the answer in a new session. Save the answer in the issue file, set it back to `todo`,
commit it, and continue that run. Start from any `wip/` branch only after comparing it with
the current code. Never merge it as is, and review the final fix in full.

## 5. Report
The coordinator reports, or the session doing the work in a solo, attended or backup run. Read only
the issue files, records and retest steps. Give **one** report:
- **Fixed, not yet confirmed in game:** each issue, its commit and review rounds.
- **Needs you or blocked:** each question, with a recommendation and any `wip/` branch.
- **Not started:** anything past the limit of 5, or that depends on something else.
- **One combined in-game checklist,** split into **Critical**, **Highly needed** and **Optional** (as in the
  test plan's Quick test): safety checks first, then any small tests needed, then
  retests, with steps in the test plan's order and each step listed once. Say where `/reload` is
  allowed. Tell the user to send all the results together in a **new session**.
- Open nits, release notes still to do, checks that didn't run, links to any worker sessions, and
  anything that didn't work (Remote Control, handoffs, the backup task).
- How to install the addon (per `.claude/workflow/installing.md`). Offer to do it, never do it unasked.

Commits happen only on the branch from step 1, plus `wip/NNN-*` for unfinished work. Never commit
to `main`, push, merge, or install the addon unless the user asks.
