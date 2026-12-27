# Pipeline

The main session orchestrates; subagents can't call each other or talk to the user.
`/spec` covers step 1 (and step 2 for small specs), `/build-ticket NNN` runs steps 2–4, and `/fix-results NNN <results>` fixes
what the in-game test finds. The last two run unattended where they can, and start worker sessions for
larger runs (add `attended` to turn that off). The details are in `.claude/workflow/review-rules.md` and
`.claude/workflow/sessions.md`. Read those only when running a skill that uses them.

**Cost rules:**
- **Test risky client behavior first** (see "Unproven client behavior" in `CLAUDE.md`).
- Start a **new Claude session for each spec** and for each set of in-game results. All state lives in files.
  - A spec with **up to 3 tasks**, or **one** in-game issue (or related group), is done by the session that
    runs the skill. Larger specs use worker sessions, and separate issues get one each.
  - During builds, switch sessions between tasks above about 150k tokens, unless only release and verify are left.
- **Don't return to a large session after a long break** (about an hour): its whole context gets
  cached again. Save the next step before a known wait, then continue in a new session.
- Use **new agents for each task**. Within a task, resume one only if it stopped less than 5 minutes
  ago or is known to be under about 80k tokens. Otherwise use a new agent of the same type, on the
  model that round calls for.
- **Limit test-only rounds:** once the addon code is approved, one fix pass and one targeted check.
  Continue only for a realistic bug or a specific safety rule the tests miss. **Any change under
  `Sofabound/` gets a full re-review**, except the release step's version edit.
- **Size tasks by how much agents must load**, aiming for under about 200k tokens each. Start agents
  with the sections they need, but let them read more.
- Run the full checks with `.claude/scripts/check.sh`: a short summary when everything passes, and
  the full log when it doesn't.
- Save cost with less repeated work, **not weaker models or reviews**.
- **Security review on `Sensitive: yes` tasks, and whenever something security-relevant is found.**
  **Design review on `UI: yes` tasks.** Everything gets a code review.
- Coders check test stubs against the Blizzard export before handing in.

1. **/spec** (skill, main session) — interviews the user, writes `docs/specs/NNN-*.md`, and has
   risky client behavior tested before approval. For a **major UI change** (new or reworked window,
   frame, ring art, picker, options control, footer or focus behavior) it first runs
   **ui-designer** (consult) to write the spec's `## Design` section in Blizzard's Forever style,
   so anything the design adds is in the in-game tests.
2. **task-planner** — spec → a task index and one file per task. For 1 or 2 tasks, `/spec` writes
   these itself after approval, by the planner's rules. The planner still does specs with 3 or more tasks, a major
   UI change or a new secure flow, or when the `/spec` session is above about 150k tokens.
3. For each task, one at a time in dependency order:
   1. **lua-coder** — implements the task + unit tests.
   2. **code-reviewer** (always), **security-reviewer** (`Sensitive: yes` tasks, or if
      something security-relevant is found) and **ui-designer** (review, `UI: yes` tasks): run in
      parallel, read-only, new agents per task.
   3. If any reviewer requests changes → back to **lua-coder** with the findings. At most 3 review rounds
      in total, then the task is blocked and needs the user.
4. **addon-tester** — verifies the whole spec's acceptance criteria, writes the manual
   in-game test plan.
5. User runs at least the plan's Quick test in game and reports **all the results together** with
   `/fix-results NNN <results>`, in a new session.

## Outside the pipeline
**addon-architect** reviews the structure of the existing code: redundancy, tangled modules, missing
shared helpers and readability. Run it **only when the user asks**, on the whole addon or the area they
name. It's read-only: pass on its report and let the user choose what to fix. Small fixes with no behavior
change go on a `refactor/` branch. Anything larger, or that changes behavior, starts with `/spec`.
