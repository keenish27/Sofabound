# Sessions, handoffs and unattended runs

Used by `/build-ticket` and `/fix-results`. Small runs are done by one session. Larger ones use a
**coordinator** session that starts **worker** sessions one at a time. Running either skill is the
user's request to do this, unless they add `attended`.

| Run | Who does the work |
|---|---|
| Build with up to 3 tasks in its index; fix run with one issue | **Solo:** the session that ran the skill |
| Build with 4 or more tasks; fix run with two or more issues | Coordinator and workers |

**A solo session** works unattended and starts no other sessions. It follows everything here except
"Coordinator": the same run file, token, checkpoints, usage limits and optional backup task. It saves its own
ID as `Worker` and puts `Coordinator: none`. Before starting, it finishes any planning, gets its answers,
and does what "Before starting" says about the Mac and keeping it awake. It doesn't need a **go** after
running an agent, because it starts no sessions.

**Not proven yet:** automatic handoffs (including whether a worker waiting for its agents wakes the
coordinator early, and whether it's woken again later) and scheduled runs. Try them on a small run
first, and update this note with what happens. If a step is refused or denied, **don't work around
it**: save progress, tell the user, and give them the command that resumes the run.

## Run file
`.run-state/current.md`, in the main checkout. Git ignores it. There's one file, so only **one run
per checkout**. Keep it short, with no conversation history or sensitive info.
```markdown
Run: build | fix, NNN
Branch: <working branch>
Status: ready | working | handoff | paused | needs-user | done
Mode: unattended | attended
Backup task: <task ID> | none
Coordinator: <session ID, if known>
Worker: <session ID, if known>
Token: <changes whenever control passes to another session>
Item: <ID> | release | verify | none
Step: <coding | review | fixing | checking | committing>, round N
HEAD: <commit>
Snapshot: <current tree ID>
Reviewed: <tree ID of the last review, with each reviewer's verdict>
Open findings: <word for word, or a file in .run-state/ that has them>
Changed files: <list, or none>
Next: <one exact next step>
Updated: <date, time and UTC offset>
```
Task and issue statuses stay in their committed files. The run file only says where work stands now.

**Starting a run:** the checkout must be clean, and the run file must be missing or `done`.
Otherwise **resume that run or ask the user**. Never overwrite an active run. When a run is done, set
`Status: done` and turn off any backup task.

**Token:** whoever passes on or takes over control writes a new token (`uuidgen`). Before each agent
start, edit, commit, status change or scheduling change, check that the file still has **your**
token. If not, stop and change nothing. If another session may still have agents running, don't
take over, because an agent can't check the token.

**Checkpoint:** update the run file before and after each agent run, after each decision, and before
each commit. Take a new snapshot whenever files have changed.

**Resuming:** check the branch, `HEAD` and a new `snapshot.sh` ID against the run file.
- **Everything matches:** do `Next`. Don't repeat finished steps.
- **`HEAD` moved only because of this item's commit:** check that commit and its committed status,
  update the run file, then continue.
- **Anything else** (e.g. a coder stopped partway): don't guess and don't change the files. Set
  `needs-user` and report the differences.

## When to switch sessions
Workers and solo sessions check this after each completed and committed item. Use
`mcp__ccd_session_mgmt__get_usage` (load it with ToolSearch) for the session's size and the plan limits.
- **Hand off if the session is above about 150k tokens.** Otherwise do the next item in the same
  session. If the size isn't available, hand off after each item. Fix runs with several issues always use
  one worker per issue.
- **If only release and verify are left, finish them** in the same session, whatever its size.
- **Hand off before any known long wait**, e.g. for an in-game test or a usage limit. An old session
  has to re-cache its whole context once its cache expires (about an hour), so switching *after* the
  wait is too late to avoid that cost. After an unplanned break of over an hour, the user should
  start a new session instead of replying in the old one.
- **Don't switch during a normal review round.** A usage limit is the exception: save a checkpoint.

To hand off, finish or checkpoint the step, make sure none of your agents are running, set `Status:
handoff` and `Next`, and end the turn with a one-line summary. **Workers never start sessions or
message the coordinator:** the app won't let it start a session in a turn that a message began.

**A solo session has no coordinator to continue it.** After setting `handoff`, it tells the user to run the
skill again in a new session, and gives them the command. If there's a backup task, set it for 10 minutes
from now, so the run continues even if the user is away.

## Coordinator
Keep it small. It doesn't investigate, code, review or read whole specs, tasks files or test plans.

**Before starting:** finish any planning and get answers to all questions while the user is there. Tell
them the Mac must stay awake with the lid open, the app must stay open, and permission requests can
pause work. With their OK, use `mcp__ccd_host__request_keep_awake` with `until: "session_idle"`. It
lets go after the session has been idle for about 5 minutes, so it may not last through long workers.

**Once workers start, don't run agents or background commands here.** Their completion notices
begin automated turns, and the app won't start a session in those. Workers can only be started:
- in a turn the user began, or
- in a `<side-sessions-event>` turn that follows one of those or another such turn.

So after an agent (e.g. the planner) has run, ask the user to reply **go**, and start the first
worker in that turn.

**To start a worker:**
1. Check that no worker is running or waiting (`mcp__ccd_session_mgmt__list_sessions` with `linked:
   true`), the checkout matches the run file, and usage is low enough (below).
2. Write a new token and `Status: working` to the run file.
3. Call `mcp__ccd_session__start_session` with `initiation: "user_asked"`, `context: "fresh"`,
   `use_worktree: false` and `wake_when_done: true`. Leave out `model` and `effort`, so they
   aren't downgraded. The prompt gives the run, item, token and done condition. It says to read
   `.claude/skills/<skill>/SKILL.md` and **act as the worker**, not to run the skill as a command. In
   `background`, give the goal, branch and key decisions, with no conversation history.
4. Save the session ID. If the start is refused, set `paused`, report it and stop.
5. Turn on Remote Control for it (below), link the new session in your reply, and end the turn.
   Don't poll.

**When woken,** use quick foreground commands to check the run file, git status, the latest commits
and the item's committed status. Don't rely on the worker's message alone.
- **`handoff`, and everything matches:** start the next worker, or report if nothing is left.
- **`working`:** it may be waiting for its agents, so an idle session isn't proof that it's finished.
  Don't start another worker. Say it's still in progress and end the turn. If it's clearly stopped or
  failed, set `needs-user` and say how to resume.
- **`paused` or `needs-user`:** report why, then stop.
- **Anything doesn't match:** stop and report it.

## Remote Control and finding sessions
The user asked for Remote Control on **every session in these runs**, so they can follow and steer
them while away. The app's default setting only covers sessions the user starts. Don't change that setting.
- **Coordinator:** call `mcp__ccd_session_mgmt__set_remote_control` (load it with ToolSearch) with
  `session_id: "self"` and `enabled: true` before starting the first worker, and with each worker's
  session ID right after starting it.
- **Worker or solo session:** call it for `"self"` as its first step. The app may refuse until a session has finished
  its first turn. If it does, try once more in the turn after the first agent finishes, then stop.
- `connecting` isn't confirmed as on. Report that, or any refusal, and carry on. Never hold up work
  for it. The app refuses it for unattended sessions, so **backup runs may not be viewable remotely**.
- Give workers clear titles, e.g. `Build 023: T3 onward` or `Fix 023: A3 camera moves`. They're linked to
  the coordinator, but may not be indented under it in the sidebar. Don't create groups or change
  the sidebar unless the user asks.

## Usage limits
Check before each item and before each agent. These are starting values: adjust them after real runs.
- **5-hour limit 70% used, or weekly limit 95% used:** don't start another item.
- **5-hour limit 85% used, or weekly limit 95% used:** don't start another agent. Let any that are
  running finish, then save a checkpoint.
- **Usage can't be read:** in an unattended run, finish the current item, then pause.

To pause, set `Status: paused`, and set `Next` to the next step and the latest reset time among the
limits reached. If a backup task was approved, set it for 10 minutes after that. Otherwise tell the
user when and how to resume. Never turn on extra usage.

## Optional backup task
A one-time scheduled run that can resume the work after a usage limit or a missed wake-up. It can't
wake a sleeping Mac. If the app is closed, it runs when the app next opens.
- **Ask first.** Before unattended work starts, ask the user if they want one, and say what it does.
  Running the skill isn't approval for it. If they say no, or creating or changing it is denied, put
  `Backup task: none` and carry on without it. Don't try another way to schedule.
- Use one task per run, `sofabound-run-NNN`, created with
  `mcp__scheduled-tasks__create_scheduled_task`, `fireAt` and `notifyOnCompletion: false` (a notice
  would begin an automated turn). If the name exists, check it's from this spec's earlier run, then
  reuse it. Never use a repeating schedule. **Create it before the first worker or item starts.** Set it
  for 10 minutes after the 5-hour limit resets, or for 5 hours from now if that isn't known.
- Change its time with `update_scheduled_task`. Only the session whose token matches may do that,
  except for a backup run that's following the rules below. Turn the task off when the run is
  `done` or `needs-user`.
- Its prompt must work without this conversation. Include the repo folder (only in the task, never in
  a committed file), the run, the skill file to read, and "follow 'When a backup run starts' in
  `.claude/workflow/sessions.md`".

**When a backup run starts:**
1. Stop without changing project files if the folder is wrong, or if the project's agents aren't
   available. Report it, and don't use general agents instead.
2. `done` or `needs-user`: turn the task off and stop. `paused`: if a limit in `Next` hasn't
   reset yet, set the task for 10 minutes after it does, and stop.
3. **Don't overlap.** Check the saved worker (or solo session) and coordinator with `list_sessions`.
   - **`handoff` or `paused`:** continue only if neither session is running.
   - **`ready`:** no work has started. Continue only if the coordinator or solo session isn't running.
   - **`working`:** never take over automatically, because an idle session may still have agents
     running or be waiting for permission. If the run file or any file in the checkout changed in
     the last 2 hours, set the task for 2 hours from now and stop. Otherwise turn the task off and
     tell the user the run looks stuck. They need to check the worker before anyone resumes it.
4. Do the "Resuming" checks and check usage. If usage is too high, set the task for 10 minutes after
   the reset and stop. Otherwise write a new token, put `Status: working` and this session as the
   worker (if its ID is known), and set the task for 5 hours from now, as the next backup.
5. **Act as the worker** for the rest of the current step or one item. Don't start other sessions.
   Then set `handoff` and the task for 5 minutes from now, unless the run is `paused`, `needs-user`
   or `done` (see the rules above). The old coordinator or solo session no longer has the token, so it must stop.

## Resuming by hand
The user runs `/build-ticket NNN` or `/fix-results NNN` in a **new** session. Before taking over a
`working` run, check the saved worker and ask the user to confirm it's stopped, with no agents
running and no permission requests waiting. Then write a new token and do the "Resuming" checks.

With `attended`, the current session does the work and starts no other sessions. It uses the same
run file and checkpoints. At each point where a handoff is due, tell the user to start a new session
and give them the command. They can choose to continue.
