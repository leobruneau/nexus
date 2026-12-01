# Parallel branches, practical lessons, known gaps

Read "Parallel branches" when the run makes one branch per item. Read the rest when writing WORKFLOW.md and MISSION.md.

## Parallel branches

A run that makes one branch per item ends with many branches that conflict with each other. In one run,
48 open pull requests had 99 conflicting pairs, and 48 of those came from every branch appending to the
same line of one file.

- Prevent overlap early. Record the files each item touches in its PLAN.md note. Every few items, scan
  the open branches for conflicting pairs (`git merge-tree` on each pair, as a script in `tools/`). When
  many branches touch one spot, such as a list of test modules, change that spot once so new entries
  don't collide (a glob or a loop instead of a list, new tests in new files), and tell the subagents in
  their brief.
- Integrate at the end, as the last PLAN.md items:
  1. Scan all open branches for conflicting pairs and group them into connected sets.
  2. Remove hotspots with the same edit committed to every branch that touches them. Identical edits
     merge cleanly.
  3. Make small "cuts": move a branch's new code or tests to a new file so it no longer collides.
  4. Group only what still conflicts into one branch per topic, resolving the conflicts with notes per
     resolution. Keep each group to one topic.
  5. Prove the final set: merge every final branch, in the planned order, into a local scratch branch and
     run the full checks, code generation and an app check on it. In one run this found two breaks that
     merged without a textual conflict.
  6. Review the combined branch with fresh subagents that didn't write the code following
     `~/.claude/skills/review/SKILL.md` (multi-axis Standards and Spec review, adversarial
     `interrogate`, `blast-radius`, `no-comments` and hygiene), plus checks for data loss, behaviour in
     the first minutes after deploy (schedules, new automation, bots or workflows, new required
     settings), races, regressions in existing flows, and any repo `verify-*` skill if present. In both
     runs, a review like this, done the next morning at the user's request, found 3 to 7 real defects
     that every per-item check had passed.
  7. If the user asked for a combined branch or pull request, open it from the proven branch following
     `~/.claude/skills/pr/SKILL.md`, with a deploy checklist in its body: settings and keys to add,
     migrations, one-off steps.
- A branch replaced by a group stays open with a "superseded by" comment, unless MISSION.md allows
  closing it and the permission check lets you. List the ones to close for the user.

## Practical lessons

- Bundle the steps of one unit of work into one job, so it waits for resources once.
- Interleave work across options, so every option has comparable coverage whenever the run stops.
- Leave shared priority resources, such as a debug queue or a shared CI runner, to their usual users.
- Run slow external commands in the background instead of blocking on them.
- Edit shared files by matching text, not line numbers, because another session may have changed them.
- Make scripts that create things on outside systems safe to run twice, e.g. by writing the created ids
  to a file and skipping what it lists. One such script crashed on a bad pattern, and because it
  records what it created, the rerun was safe.
- Plugin skills may not load in a background session with the Skill tool. Give their SKILL.md paths in
  WORKFLOW.md, so a subagent can read the file and follow it by hand. Skills that ask the user questions
  or publish to a tracker need a stated replacement: the orchestrator decides and logs, output goes to
  files.

## Not covered yet

- Disk space and quotas: nothing checks them. Estimate output size at setup.
- Secrets: keep keys and tokens out of the run directory, which every agent and the user read. A secret
  scanner that checks every pushed branch fails every change once one branch has a key-shaped literal, so
  tests build fake tokens at run time.
- Permission prompts: a session that hits one stalls, and the watchdog's replacement hits the same
  prompt. Pick a permission mode that covers the planned commands. See "Permission refusals" for what the
  `auto` mode check refused.
- Lid closed: `caffeinate` stops idle sleep but not sleep from closing a laptop's lid. The watchdog then
  logs the wake-up and waits, so the run loses the time but doesn't double up orchestrators.
- Non-code work has no test suite. Until a rule exists, cite a source for every claim in the results.
- Goal drift: no rule yet makes orchestrators re-read MISSION.md during long stretches between handoffs.
  With handoffs every 15 minutes, each orchestrator reads it fresh.
- Tested in real runs: launches, handoffs, the stop condition, `launch_summary.sh` stopping the timers,
  and one watchdog relaunch after the machine slept. Not yet: STOP_AT and SUMMARY_AT firing, the MAX_ORCH
  stop, CANCEL_CMD, a recovery that had to rebuild State, and the watchdog's sleep detection.
