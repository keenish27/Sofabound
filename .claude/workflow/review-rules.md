# Coding and review loop

Used by `/build-ticket` (per task) and `/fix-results` (per issue). "Item" means either one.
Work on **one item at a time**. Parallel items mix their changes in one checkout, which breaks
snapshots, checkpoints and focused reviews.

## What to give each agent
- The item file, the spec sections and acceptance criteria it cites, and its `Read first` list.
- The `docs/client-facts.md` sections it touches, by heading.
- Relevant `Carry to` notes, copied from earlier records. Don't send whole records.
- Reviewers also get the changed files. For re-reviews, see "Re-reviews" below.
- The Blizzard export path, when behavior must be checked.
- Agents start with this and **may read anything else they need** to be sure. Never withhold
  context to save cost.

## Loop
1. **Code:** run **lua-coder** (model below).
2. **Snapshot:** run `.claude/scripts/snapshot.sh` and save the ID in the run file (or your notes
   if there's no run file). Every review is of a snapshot.
3. **Review**, in parallel, with new agents for each item:
   - `Sensitive: yes` → **code-reviewer** and **security-reviewer**.
   - `Sensitive: no` → **code-reviewer**. Add a security review if it flags something
     security-relevant, or if the changes turn out to touch something sensitive.
   - `UI: yes` → also **ui-designer** in review mode, with the spec's `## Design` section. Items
     with no `UI` line (older tasks, fixes) get one only if they change how something looks or reads.
4. **Decide** (below). Before completing an item, run `.claude/scripts/check.sh`. Exit 0 is a pass.
   Exit 1 is a blocker. Exit 2 (pending tests) isn't verified: follow CLAUDE.md "Tooling".
   A failure found here goes through the same loop as a finding.

## Decide
Reviewers label each finding `code`, `test` or `risk`.

- **`code` findings** (blocker, should-fix, critical, high or medium): send them, word for word with
  `file:line`, to lua-coder. **Any change under `Sofabound/`, however small, gets a full re-review
  by every reviewer the item needs.** Earlier approvals no longer count. (The release step's
  version edit is the only exception.)
- **`test` findings only, and the addon code is approved** (tests, stubs, static checks, docs):
  one fix pass, then one targeted check by the same type of reviewer that raised each one.
  - After that, do another round **only** if a test still misses a realistic bug, or a specific
    safety rule (CLAUDE.md, the spec or the item) that an ordinary edit could break. The reviewer
    must name the bug or rule. Record everything else as an open nit and finish.
  - Deliberately disguised or indirect code getting past a text check never blocks. Human review
    covers that.
  - If this pass changes anything under `Sofabound/`, it needs the full re-review above.
- **`spec` findings** (ui-designer: the Design section is wrong or incomplete): ask the user and
  update the spec. Don't send them to lua-coder until the user has decided. In an unattended run,
  the item is `needs-user`.
- **`risk` findings** (unproven client behavior): follow "Unproven client behavior" in CLAUDE.md.
  Don't build anything that depends on it until it's tested, `confident` by those rules, or
  the user accepts the risk. The session running the work decides that, not the lua-coder.
- **`conflict` findings** (ui-designer: an existing Sofabound pattern differs from Blizzard's): don't
  loop. Put them in the record's `Pattern conflicts` line and in the final report for the user.
- **Nits and low findings:** record them, don't loop.
- **At most 3 review rounds in total**, test-only checks included. If something that must be
  fixed is still open after round 3, the item is `blocked`. Never mark it done to stay within the limit.
- If an agent says the item or spec is wrong or ambiguous, ask the user. In an unattended run,
  mark the item `needs-user` instead.

## Resume an agent or start a new one
Subagent caches last about 5 minutes. After that, resuming re-caches everything the agent has read.
- **Resume it** only within the same item, and only if it stopped less than 5 minutes ago or its
  context is known to be under about 80k tokens. If you don't know its size, go by the time.
- **Otherwise start a new agent** of the same type, on the model this round calls for. Never use
  a weaker model because the agent is new. Give it:
  - the item file, its cited spec sections, and the relevant safety rules
  - the open findings, word for word, and what was decided about earlier ones
  - the changed files, and the old and new snapshot IDs if there has been a review

## Re-reviews
Take a new snapshot. Start from `git diff <last reviewed> <new>`, which includes new files.
- **Full re-review:** also check the whole item (`git diff HEAD <new>`) and any code the changes
  affect. The smaller diff shows where to start, not where to stop.
- **Targeted check:** check the named findings and that the fixes didn't weaken other tests.

## Models
Defaults are in `.claude/agents/`: opus for task-planner, code-reviewer, security-reviewer,
ui-designer and addon-architect;
sonnet for lua-coder and addon-tester. Change **lua-coder's** model only in these cases, and say so:
- `Sensitive: yes` → `opus` for every round.
- The item failed review twice (any model) → `fable` for the third round, the last one before `blocked`.
  - **If Fable can't be used** (e.g. it needs usage credits, is rate limited or isn't offered), run
    the same round on `opus` right away. Compare snapshots first: if the failed run left partial
    edits, ask the user (unattended: `needs-user`). Record "Fable unavailable, ran on Opus".
    An account-wide usage limit isn't this case: see "Usage limits" in `sessions.md`.
  - Any other failure is a real problem: report it and ask the user (unattended: `needs-user`).

Never downgrade the reviewers or planner to save cost, and don't use haiku for any agent. Save cost
with less repeated work and smaller contexts, not weaker checks.

## Record
When an item completes, write its record in **its own file**, so later agents don't have to read it.
Aim for about **15 lines**: results and decisions, not the review's history. Leave out any line that would
only say "none". **Always keep** `Security` and `Design`, so a skipped review is never hidden, and every
`Carry to` note and unverified item, even if that takes more lines.
```markdown
# Record: <item ID>: <title>
- Completed: YYYY-MM-DD
- Files: <each file, (new) or (edit)>
- Review rounds: N (<one line per round: what was flagged and fixed>)
- Coder model: <model, and why if it isn't the default>
- Security: PASS (<findings fixed, or "no findings">) | not needed (Sensitive: no)
- Design: APPROVE (<findings fixed, or "no findings">) | not needed (UI: no)
- Tests: <added/updated>, luacheck clean, busted N passing, N pending
- Open nits: <unfixed nits and low findings>
- Pattern conflicts: <ui-designer `conflict` findings for the user>
- Unverified: <anything only checkable in game>
- Carry to <item ID, test plan or release>: <one short note per line>
```
Commit it with the item's code.

## Set unfinished work aside
When an item is `blocked` or `needs-user` and has uncommitted changes, move them before going on:
1. Check that every change belongs to this item. If not, or if you're unsure, **stop the run**.
   Never stash, discard or reset changes.
2. `git switch -c wip/NNN-<item>` in lowercase, e.g. `wip/024-t3` (add a number if that name exists), `git add` the item's files by
   name, and commit as `[NNN <item> WIP] <why it stopped>`. This branch is never merged as is.
3. `git switch` back to the working branch and check that `git status --short` is empty.
4. Commit the item's status, the reason and the `wip/` branch name there. Continue only with items
   that don't depend on it.
