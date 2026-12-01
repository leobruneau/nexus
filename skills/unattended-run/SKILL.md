---
name: unattended-run
description: Run a long task unattended through chained background orchestrator sessions with a fixed mission, stop conditions, watchdog, and final summary.
disable-model-invocation: true
---

# Unattended run

You are "orchestrator root". You set up the run with the user, then hand the work to background
orchestrator sessions. When the stop condition is met, a final summary session reviews everything. The
user reads the result later, so everything that matters goes into files in the run directory, not into
chat.

## Roles

| Role | What it is | Default context budget | Job |
|---|---|---|---|
| orchestrator root | this session, the one the user talks to | hand off below ~120K | set up, launch orchestrator 1, write ROOT_HANDOFF.md |
| orchestrator N | `claude --bg -n "<TAG> \| O<N>"` (`HARNESS=claude`) or Rex tab `O<N>` running `agy -i` (`HARNESS=agy`) | hand off at ~150K | plan, decide, delegate, review, log, check the stop condition |
| subagents | Claude Agent tool (`sonnet`) or Antigravity `invoke_subagent` (`Model: "flash"` / shared subagents) | small | one narrow task, a report file and a reply of 150 words or fewer |
| final summary | `claude --bg -n "<TAG> \| FS"` (`HARNESS=claude`) or Rex tab `FS` running `agy -i` (`HARNESS=agy`) | | review every orchestrator, write FINAL_SUMMARY.md, do the end-of-run checks |
| watchdog | `tools/watchdog.sh`, a detached shell loop | | launch a new orchestrator if LOG.md goes silent |

Orchestrators are separate background sessions, not subagents. Under `HARNESS=claude`, the user lists and
opens them with `claude agents` and `claude attach <id>`. Under `HARNESS=agy`, `bg_launch` creates one Rex
session labeled `<TAG>` (following the `bg-session` skill) and adds each orchestrator and `FS` as a tab
(`O1`, `O2`, ..., `FS`), so the user inspects them with `rex ls` or in the Rex app. Measure context with
`tools/ctx` (this skill's `scripts/ctx`), `/context` or the transcript's token counts; estimate only if
none works. The user may set other budgets.

When the user comes back, they open the final summary session and keep working there: questions, review
and merge, deploy, cleanup, often the next run. Nobody has woken the original root session in past runs.
So the final summary session does the end-of-run checks, and a session that was the final summary of an
earlier run can be root of the next one.

## Session names

Each run has a TAG of two lowercase words joined by a hyphen that say what the run works on, e.g.
`mirror-zeroshot` or `issue-backlog`. Use three words when two would be vague or are already taken. Every
background session of the run is named `<TAG> | <role id>`: `O1`, `O2`, ... for orchestrators (including
one the watchdog starts in recovery) and `FS` for the final summary. The user can then pick out one run's
sessions in `claude agents`, and two runs never share a session name.

Root picks TAG from the goal, then runs `scripts/check_tag.sh <TAG> <parent of the run directory>`. It
exits 0 when the tag is well formed and free, 1 when an open session or an earlier run folder uses it,
and 2 when the format is wrong. If the tag is taken, add or change a word and check again. Root sets TAG
once, writes it into `tools/run.env` and shows it to the user at step 7. TAG then never changes. Only
`launch_orchestrator.sh` and `launch_summary.sh` start background sessions, so names stay consistent, and
`launch_orchestrator.sh` never gives two sessions the same number. If root is itself named after an
earlier run (`<old TAG> | FS`), suggest at step 9 that the user `/rename` it to `<TAG> | root`.

## The run directory

Each run gets a folder named `unattended-run-<YYYY-MM-DD-HHMM>-<TAG>`, stamped with the time root starts
the setup, e.g. `unattended-run-2026-11-01-1108-amber-falcon`. It is the one place every agent goes for
the mission, earlier results and the run's tools. Every subagent brief names it, so no agent works from a
retold version of the goal.

```
unattended-run-<YYYY-MM-DD-HHMM>-<TAG>/
  MISSION.md         goal, setup answers, stop condition, backstops, rules, handoff procedure (read-only)
  SUMMARIZER.md      brief for the final summary session (read-only)
  COORDINATOR.md     facts, tools, lessons and the current State
  PLAN.md            work queue with a status per item, and dated changes
  LOG.md             append-only log; the scripts read some of its lines
  decisions.tsv      optional append-only table of technical decisions (written with show-me-your-work's log.sh)
  ROOT_HANDOFF.md    what root set up and what is left to do at the end
  inputs/            earlier results, data and notes the run may reuse, each described in inputs/README.md
  tools/             run.env, this skill's scripts, the run's own scripts, work.pids and timer.pids
  results/           everything the run produces; WORKFLOW.md holds the per-role briefs
  repo/              in a git project, a detached worktree at the base branch (the workspace)
  worktrees/         in a git project, one worktree per item, outside repo/
  work/              the workspace, only when the project has no version control
  SUMMARY.md         written by the last orchestrator
  FINAL_SUMMARY.md   written by the final summary session
```

## Scripts

Root copies this skill's `scripts/` into `tools/`. Every script reads `tools/run.env` and logs to LOG.md.
They need bash, GNU or BSD `date` and `stat`, perl on macOS for `setsid`, and either `claude` on PATH
(`HARNESS=claude`) or `rex`, `agy`, and `jq` on PATH (`HARNESS=agy`). Under `HARNESS=agy`, commands that
invoke `rex` (`check_tag.sh`, `launch_orchestrator.sh`, `launch_summary.sh`, `sessions.sh`) must run
outside the terminal sandbox (`BypassSandbox: true`); the detached `watchdog.sh` reaches Rex directly.

| Script | What it does |
|---|---|
| `launch_orchestrator.sh <N> [recovery]` | starts orchestrator N with a prompt that gives its number and its predecessor's session id. Logs `launch orchestrator N <id>` and, unless it is a recovery launch, `handoff orchestrator <caller> -> <N>`. If N was launched before, it takes the next free number and names the caller as the predecessor. Above MAX_ORCH it stops the run and starts the final summary instead |
| `launch_summary.sh` | starts the final summary session once, stopping the background work first if nothing has, then stops the watchdog and timers in `timer.pids` other than its caller. A second call only logs a skip |
| `stop_work.sh` | kills each process group listed in `tools/work.pids`, runs CANCEL_CMD, logs `run stopped` |
| `run_at.sh "<YYYY-MM-DD HH:MM>" <command>` | runs a command at a set time outside any Claude session. Refuses a past time, logs its PID |
| `watchdog.sh` | every minute, if LOG.md has been silent for WATCHDOG_MIN minutes, launches the next orchestrator in recovery mode, or launches the final summary if the run stopped and LOG.md goes silent without one. After a clock jump (machine sleep) it logs the wake-up and restarts the count. Exits once the final summary has started |
| `start_timers.sh` | starts `watchdog.sh` and, when STOP_AT or SUMMARY_AT is set, the `run_at.sh` timers, all detached. On macOS it also starts `caffeinate` for the watchdog's lifetime. Skips what already runs, then prints each process in `timer.pids` as alive or not running |
| `log.sh "<text>"` | appends `- <date time> <text>` to LOG.md with the time from `date`. Agents log through it |
| `sessions.sh` | lists the run's `<TAG> \| ...` sessions with their state and prints a `! claude stop <id>` line for each, for the user to paste |
| `check_tag.sh <tag> [<parent dir>]` | checks that a TAG is 2 or 3 lowercase words and not in use. Root runs it from the skill folder before the run directory exists |
| `ctx [session_id] [max_tokens]` | prints the session's context use, e.g. `29.2K / 1000K tokens (2.9%)`, from its transcript. Reads `$CLAUDE_CODE_SESSION_ID`; lags one API call |
| `setsid` | a perl stand-in for macOS, which has no setsid(1). `common.sh` puts `tools/` last on PATH, so a real setsid wins |
| `common.sh` | helpers the others source |

The scripts find their state in these LOG.md lines. Agents never write them by hand and never reword them:
`launch orchestrator N <id>`, `handoff orchestrator N -> M`, `run stopped`, `final summary launched <id>`.
The final summary session writes `final summary written`.

To start a detached script by hand, use `nohup setsid <script> ... >/dev/null 2>&1 </dev/null &` with
absolute paths (`tools/setsid` on macOS).

### Placeholders

The templates use `<...>` placeholders. These need a choice:

| Placeholder | Where | How to choose |
|---|---|---|
| RUN_NAME | run.env, templates | short name of the task plus the date |
| TAG | run.env, MISSION.md, SUMMARIZER.md | 2 or 3 words naming the task, checked with `check_tag.sh`; see "Session names" |
| RUN_DIR, WORKSPACE | run.env, templates | absolute paths, from setup steps 3 and 5 |
| PREFIX | run.env, MISSION.md, SUMMARIZER.md | short lowercase tag for every job and process the run starts, e.g. `ur1101_` |
| HARNESS | run.env | `claude` (`claude --bg`) or `agy` (`rex` + `agy -i`) |
| PERMISSION_MODE | run.env | the mode the user agrees to (`auto` for Claude `--permission-mode` or `agy --mode`, or `dangerously-skip-permissions` for `agy`). A session that hits a permission prompt stalls, because nobody answers |
| MAX_ORCH | run.env | backstop on the number of orchestrators. See setup step 4 for sizing; default 10 |
| STOP_AT, SUMMARY_AT | run.env, MISSION.md | see "Time limits"; empty without a time component |
| WATCHDOG_MIN | run.env | default 45. Longer than the 20-minute logging interval plus the slowest single step |
| CANCEL_CMD | run.env | a command that cancels the run's jobs in a scheduler or CI by PREFIX; empty if the run starts none |
| CTX_TOOL, BUDGET | MISSION.md | the context tool found at setup, default RUN/tools/ctx; default budget 150K |
| RETRIES, NO_PROGRESS_MIN | MISSION.md, PLAN.md (RETRIES) | attempts before an item counts as blocked (default 2); minutes without a finished item before the run stops (default 180, longer than the slowest item) |

Take every date and time in the templates from `date '+%Y-%m-%d %H:%M'`. Root once typed setup times by
hand and wrote them 15 minutes ahead of the clock.

## Setup (root)

1. Ask the user, in one message. First check for `/kickoff` outputs in the project (spec files in
   `docs/specs/` or `.scratch/`, and ticket files produced by `/to-tickets`) and for an earlier
   `unattended-run-*` folder for the same project. If `/kickoff` outputs exist, offer to ingest the
   spec into `inputs/` and import the tickets and their blocking edges into `PLAN.md`. If an earlier
   run exists, read its MISSION.md and offer its answers as defaults, so the user answers only what
   differs.
   - Where to put the run directory. Suggest the folder next to the earlier runs, or the project root,
     and say whether version control ignores that path.
   - The stop condition: a time ("by 08:00"), a completion criterion ("every open issue in the tracker
     is resolved or marked blocked", "the test suite passes", "the metric reaches X"), a budget, or a
     combination ("whichever comes first"). If it names a tracker, ask where it lives (markdown files,
     a GitHub repo, another system) unless the project makes it obvious. If it names a budget, ask
     what it measures: hours, orchestrator count, jobs or money.
   - A backstop, if the stop condition has no time component: a latest end time, a maximum number of
     orchestrators, or both. A completion rule that can't be met would otherwise keep the run going.
   - Which outside actions the run may take: commits, pushes, pull requests, closing or commenting on
     issues, messages, spending money. Suggest "none beyond files in the workspace and the run directory".
   - How the result should arrive, when the run produces many changes: one change per item, a combined
     branch or pull request for a single review and deploy, or both. In past runs the user wanted one
     combined pull request, and the run that didn't make one left that work to the final summary session.
   - Scope questions the task raises: items to skip, items too big for the run (split them, or do a
     first slice), how deep the per-item workflow goes for small items.
   - The permission mode for the background sessions.
   - The goal, if the request leaves it unclear.

   Wait for the answers. Start nothing before the user replies. The user may add requests while you
   work, such as a cleanup before the start or new issues to include. Treat each one as a setup answer:
   quote it in MISSION.md and show it at step 7.
2. Read the project's instructions (CLAUDE.md, AGENTS.md, README), the user's global instructions and any
   handoff notes the user points to. Copy every constraint that affects the work into MISSION.md word for
   word, including the global ones, because a background session may not load them. Standing decisions
   from earlier sessions ("never work on #69", "every push to main deploys") count. Add no constraint the
   instructions don't state.
3. Choose the workspace. In a git project, create a detached worktree at the base branch in `repo/`
   inside the run directory, so the user's checkout stays clean, and give every item its own worktree
   and branch under `worktrees/`. Use absolute paths with `git worktree add`, because a relative path
   run from `repo/` put the worktree inside `repo/`. Create worktrees one at a time, because two in
   parallel hit a git config lock and left a branch without its worktree. Put that in a
   `tools/new_wt.sh <id> <slug>` script that also installs dependencies. Without version control, copy
   what the run will change into `work/` and work there. Record the path.
   - Under `HARNESS=claude`, `claude --bg` refuses a workspace that isn't trusted ("Workspace not
     trusted"). A folder is trusted when it or a parent has `"hasTrustDialogAccepted": true` in
     `~/.claude.json`; a project the user already opens in Claude usually is. Otherwise put the run
     directory under a trusted project, or ask the user to run `claude` once in the workspace from their
     own terminal and accept the prompt. (`HARNESS=agy` has no trust prompt.)
   - If root itself runs inside an isolated worktree, the permission check refuses git commands aimed
     at another checkout ("points git at a directory computed at runtime"). Leave the worktree first.
4. Measure what limits throughput before planning, and size the plan and MAX_ORCH to it. For work done
   by agents, orchestrator context and review time limit throughput, not CPU cores. Numbers from two
   issue-backlog runs: a sonnet subagent finished a small issue in 2 to 5 minutes; an orchestrator
   reviewed and shipped 7 or 8 items in 12 to 20 minutes before reaching 150K tokens; 44 issues took 8
   orchestrators and 2 hours, where the plan had assumed 8 hours. So plan about 7 items per
   orchestrator, plus one or two orchestrators for integration at the end. For jobs on machines
   (training, simulations, CI), measure one unit and the number that can run at once (cores, GPUs,
   scheduler queue, CI runners, API rate limits). Run the project's checks once on the base branch and
   record their time.
5. Pick TAG from the goal and check it with `scripts/check_tag.sh` from this skill's folder. Create
   the run directory with the layout above. Fill in MISSION.md, SUMMARIZER.md, COORDINATOR.md,
   PLAN.md, run.env and results/WORKFLOW.md from this skill's `templates/` folder, copy `scripts/` into
   `tools/` and make the scripts executable. When ingesting `/kickoff` outputs, import the tickets from
   `/to-tickets` and their blocking edges into `PLAN.md`'s queue and `depends on` column. Create an
   empty LOG.md. Make MISSION.md and SUMMARIZER.md read-only. Read
   `references/orchestrator-rules.md` and `references/parallel-branches-and-lessons.md` first:
   MISSION.md must carry those rules, and the lessons apply to every run.
   - Write `results/WORKFLOW.md` yourself: one brief per subagent role, the outputs each writes to
     `results/`, and the policy for settling review findings without the user. Orchestrator 1 once
     wrote it and spent its first context on that.
   - Build the run's own tools in `tools/` and smoke-test each one: a checks script that runs every gate
     the project's CI runs (tests, lint, type checks, generated-code drift) and prints one exit code per
     gate; scripts to start and stop the app for a hands-on check; a browser runner if the work has a UI.
     A CI job the local checks script skipped turned two pull requests red after they opened. Tools copied
     from an earlier run carry its paths and PREFIX; read them from `run.env` instead.
6. Fill `inputs/`. Copy or link `/kickoff` spec and ticket files into it and record them in
   `inputs/README.md`. Look for earlier `unattended-run-*` folders in the parent folder of the run
   directory, and in the places the user or the project names. Link what the plan will use, and describe
   each item in `inputs/README.md`: where it came from and what it shows. Read each earlier run's
   FINAL_SUMMARY.md and COORDINATOR.md lessons, and copy the ones that still apply into COORDINATOR.md
   "Lessons from earlier runs". If nothing applies, write that in the file.
7. Show the user the whole setup in one message: run directory, TAG and the session names it gives,
   workspace, the goal as quoted, the stop condition with its check and backstops, STOP_AT and
   SUMMARY_AT, allowed outside actions, permission mode, the constraints copied and the first PLAN.md
   items. Wait for the user to confirm, and fix what they correct. Re-read the tracker or the inputs just
   before launch, because new issues appeared during setup in one run.
8. Run `<RUN_DIR>/tools/start_timers.sh`. It starts the watchdog, `caffeinate` on macOS and, if STOP_AT
   is set, the STOP_AT and SUMMARY_AT timers. Check that it lists each one as alive and that LOG.md has a
   PID line for each. If `run_at.sh` refused a time, correct run.env and run `start_timers.sh` again. On a
   laptop, tell the user to keep it on power with the lid open, because the machine slept for an hour
   mid-run once.
9. Run `tools/launch_orchestrator.sh 1` (with `BypassSandbox: true` under `HARNESS=agy`). If it fails (no
   `claude`/`rex`/`agy` command, no `--bg` support, permission mode rejected), stop and tell the user.
   Don't do the work in this session instead. Within a few minutes, check that orchestrator 1 has written
   its first LOG.md line. Tell the user the session id, the session name (`<TAG> | O1` for Claude, or Rex
   session `<TAG>` tab `O1` for `agy`), the run directory path, and that the final summary session (`FS`)
   is the one to open when they come back.
10. Write ROOT_HANDOFF.md: what you set up, the PIDs, anything you left on purpose (your own worktree,
    branches), and the steps in "At the end". Then end your turn without polling.

## Time limits

If the user gives a time limit, set STOP_AT to that limit minus about 30 minutes and SUMMARY_AT to STOP_AT
plus 15 minutes, so the final summary is done by the limit. Orchestrators start no work that can't finish
before STOP_AT. From 30 minutes before STOP_AT, they don't hand off. They write SUMMARY.md themselves.
If the run ends with an integration item, give it a latest start time in PLAN.md, so the clock can't
leave a pile of unintegrated branches.

## Stop condition and backstops

- An orchestrator checks the stop condition when it starts, after each unit of work finishes, and at
  least every 20 minutes. Each check is a LOG.md line `stop-check: met|not met|unknown, <evidence>`.
  These lines also tell the watchdog the orchestrator is alive. A script that compares the tracker with
  the open changes makes the check cheap and repeatable.
- `unknown` means the check itself failed, e.g. the tracker was unreachable. Log the error and retry at
  the next check. After 3 `unknown` checks in a row, mark the items that depend on the tracker blocked.
- An item is blocked when it failed RETRIES times, or when it needs something no agent can give: a human
  decision, a credential, or an outside action MISSION.md doesn't allow. Mark it blocked in PLAN.md with
  the reason, log it and move on. Nobody is there to answer questions, so no agent waits for one.
- Besides the stop condition, the run stops when any of these holds:
  - every PLAN.md item is done or blocked;
  - no item has finished for NO_PROGRESS_MIN minutes;
  - STOP_AT arrives (the timer runs `stop_work.sh`);
  - orchestrator MAX_ORCH would hand off (`launch_orchestrator.sh` refuses and starts the summary).
- When the run stops, the orchestrator runs `tools/stop_work.sh`, writes SUMMARY.md and runs
  `tools/launch_summary.sh`. Running either script twice is safe.
- When the run produces many branches, make the stop condition include the integration proof (see
  `references/parallel-branches-and-lessons.md`), so "every item has a change" doesn't count as done
  while the changes conflict.

## Documents

Agents pass information to each other only through the files in the run directory, never by retelling it,
because retelling drifts from what the user asked.

- `MISSION.md` (read-only) quotes the user's goal, ideas, setup answers, constraints and allowed outside
  actions word for word, says what each answer accepts from root's proposal, and gives the stop
  condition, backstops, hard rules, recovery steps and handoff procedure. It wins over every other file.
  No agent may change the goal, the stop condition or a backstop. Only root edits MISSION.md, only to fix
  a factual error, and logs the fix in LOG.md.
- `SUMMARIZER.md` (read-only) is the final summary session's brief.
- `COORDINATOR.md` holds facts, tools and lessons that change during the run, and a State section. Each
  orchestrator rewrites State at handoff with every field the template lists.
- `PLAN.md` holds the work queue: one row per item with id, description, dependencies, status (`todo`,
  `running`, `review`, `done`, `blocked`), attempts (failed attempts only) and a note (result or blocking
  reason). `review` means the subagent finished and the orchestrator hasn't reviewed the work yet.
  Reordering goes in a dated "Changes" section with the reason. A small `tools/plan_set.py <id> <status>
  [attempts] [note]` that edits one row saves reading and rewriting the table.
- `results/WORKFLOW.md` holds the subagent role briefs. When a lesson shows a brief is wrong, fix the
  brief as well as noting the lesson, because one run's wrong file list stayed wrong in the brief to the end.
- `LOG.md` is append-only, one timestamped line per result, launch, handoff, stop check and failure,
  preserving the protocol lines the watchdog and orchestrator scripts read. Agents write it with
  `tools/log.sh`, because orchestrators that typed their own times wrote lines up to an hour ahead of
  the clock.
- `decisions.tsv` is an optional append-only table for human-auditable technical decisions, managed via
  `~/.claude/skills/show-me-your-work/scripts/log.sh`. Keep `LOG.md` for watchdog and orchestrator
  protocol lines alongside it.
- `inputs/README.md` lists the reusable material. An agent that reuses an input names it in LOG.md.
- `SUMMARY.md` comes from the last orchestrator and `FINAL_SUMMARY.md` from the final summary session.

## Orchestrator rules

`references/orchestrator-rules.md` holds the full rules (start and context, recovery, work, permission
refusals, handoff). MISSION.md repeats them for the orchestrators. Root reads that file at setup step 5.

## At the end

The final summary session follows SUMMARIZER.md. It writes FINAL_SUMMARY.md, ending with a "When you
return" section: merge order, deploy steps, side effects of merging, and paste-ready commands for what
the run could not do itself (`! claude stop <id>` from `tools/sessions.sh`, closing superseded changes,
removing worktrees). Because the user opens that session when they come back, it also answers their
questions and does the follow-up work they ask for. It works from a detached worktree, so it never holds
a branch the user wants to check out.

If the user wakes root instead, root reads ROOT_HANDOFF.md, LOG.md and FINAL_SUMMARY.md. Check that
LOG.md has `run stopped` and `final summary written`. If the stop condition is met but no summary was
launched, run `tools/launch_summary.sh` and wait for it. Run `tools/sessions.sh` and give the user its
stop lines. Check FINAL_SUMMARY.md's claims against LOG.md, and give the user the headline findings, the
run directory path and the next steps. Remove worktrees and scratch branches only after the user has
merged or said so.

Known gaps and untested paths (disk quotas, secrets, lid-closed sleep, goal drift) are in
`references/parallel-branches-and-lessons.md`, "Not covered yet".
