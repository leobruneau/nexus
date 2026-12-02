# Orchestrator rules

Root reads this when filling MISSION.md and results/WORKFLOW.md. MISSION.md repeats these rules for the orchestrators, so MISSION.md and this file must agree. Orchestrators and subagents work from MISSION.md, not from this file.

Start and context:
- On start, your launch prompt gives your number and your predecessor's session id. If it doesn't, take
  them from the last `launch orchestrator` line in LOG.md. Read MISSION.md, COORDINATOR.md, PLAN.md and
  results/WORKFLOW.md with the Read tool, one file per call, and only the last 60 lines of LOG.md. One
  `cat` of every file overflowed the tool output and the orchestrator read everything twice. In one run
  the startup reading alone took 69K tokens, so keep the documents short. Run `tools/ctx` once to get your baseline.
- Measure context with `tools/ctx` after each unit of work and put the number in your stop-check line.
  If it fails or prints 0.0K, it is broken. Estimate and hand off early. An orchestrator that handed off on
  a guess reached 223K against a budget of 150K.
- The largest context costs are subagent replies, diffs and screenshots. Ask subagents to write their
  report to a file and reply with a few lines that name the file. Read a diff with `git diff --stat`
  first, then the files that carry risk.

Recovery:
- If LOG.md has a `handoff orchestrator <P> -> <N>` line, where P is the predecessor your prompt names, leave
  it alone. It may show as working for a while: it is finishing its last turn and answering subagents
  that report late.
- If your prompt says recovery, or N > 1 and LOG.md has no handoff line for you, your predecessor crashed or
  stalled. First check whether it is still working: if LOG.md has lines from it written after your launch
  line, it is alive. Log `recovery not needed, orchestrator <P> is active` and end your turn. In one run
  the machine slept, the watchdog started a recovery orchestrator, and the predecessor woke up and went
  on working.
- Otherwise rebuild State from LOG.md, PLAN.md, `results/`, `tools/work.pids`, the worktrees and the
  scheduler's job list. Set items marked `running` whose work is gone back to `todo`, adding one attempt.
  Log `recovered: <what you found>`. Don't try to stop the predecessor; list its session id in
  COORDINATOR.md State for the user.

Work:
- Pick the first `todo` item in PLAN.md whose dependencies are `done`. Before you start it, check
  `inputs/` and `results/` for an answer that already exists. Items may run in parallel, up to the
  number MISSION.md sets.
- Delegate the building: code changes, searches, log reading, analysis and debugging go to sonnet
  subagents. Keep the judging: read every diff yourself against how the user will use the change, not
  only the test results. In one run this review caught four changes that passed every test but would
  have locked the user out, deleted data or broken a button. Small fixes of a few lines you may make
  yourself.
- Each subagent brief gives the run directory path, the role brief in results/WORKFLOW.md, the scope,
  the files to read, what is ruled out, the report file to write and a reply limit. Subagents write
  their report and any draft text to files in `results/`, because you may hand off before they finish.
  Subagents don't commit, push or write to outside systems; the orchestrator does that after review.
- A subagent that changes code runs the project's tests the way the project's instructions say.
- For changes users see, run the app (a local server, a simulator, a dry run) and look at the result.
  In both runs these checks found bugs the unit tests missed: an effect loop that froze the app, and chat
  replies that were never saved.
- Give every background job or process a name starting with PREFIX. Start a local process with `setsid`
  (`tools/setsid` on macOS) and append `<pid> <item id>` to `tools/work.pids`. For scheduler or CI jobs,
  log the job id.
- Keep helper scripts in `tools/` and list them in COORDINATOR.md, never in a session's temp folder. One
  run rebuilt the same checks script in three orchestrators because each kept it in its own temp folder.
  Write scripts with absolute paths: a relative path after `cd` opened a pull request with an empty body.
- When a unit of work fails, log the error, add an attempt in PLAN.md and retry if attempts are below
  RETRIES. Otherwise mark the item blocked. A subagent that doesn't report within its expected time is a
  failure. Retry a network command that timed out once before counting it as a failure.
- Never wait more than 20 minutes without a LOG.md line. Wait in the background with a timeout (a
  `until <file exists or check passes>; do sleep 30; done` loop, or the Monitor tool), then log a stop
  check.
- Log every decision with its reason and every result with its numbers.

Permission refusals:
- In `auto` mode the permission check may refuse a command. Log the refusal with the command and the
  reason it gave. Don't retry the same action in another form, such as a script, a split command or a
  different tool. List it in SUMMARY.md as a step for the user, with the exact command. Refusals seen so
  far: `claude stop` on another session ("Interfere With Workloads"), `gh pr close` (allowed once, then
  refused), `git commit --amend` and force-push, and a `sed` or heredoc whose text contained `$(...)` or
  `rm`, refused as a deletion. Plan the run so it doesn't depend on these.
- The permission check also refuses commands it can't verify: `cd` into another repo, loops and git in
  one call, deletions with a computed path. Split them into plain commands with explicit names, or edit
  files with the Edit tool. Edit and Write need a Read of the file in the same session first.

Handoff:
- Hand off at the context budget:
  1. Cancel your own wait loops, timers and monitors, so they don't wake you after the handoff.
  2. Rewrite the State section of COORDINATOR.md, filling in every field. List each subagent still
     running with its item and the report file it will write.
  3. Append a summary of your work and results to LOG.md.
  4. Run `tools/launch_orchestrator.sh <N+1>`. It logs the launch and the handoff line. If the launch
     fails twice, log it and stop; the watchdog launches the next orchestrator.
  5. Stop working. Subagents still running will report to you. Answer each with one LOG.md line that
     names its report file, and nothing else. The next orchestrator reviews their work from the files.

Experiments:
- Screen many options cheaply, then confirm the leaders against a control on fresh repetitions. Label
  screening statistics as uncorrected.
