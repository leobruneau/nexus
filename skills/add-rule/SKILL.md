---
name: add-rule
description: Propose compact, verified edits to untracked machine-specific rules in ~/nexus/workspace/rules/local.md and ~/nexus/workspace/rules/local/.
argument-hint: "<environment fact, constraint, or edit>"
disable-model-invocation: true
---

# Add rule

Propose compact, verified additions, updates, or removals for untracked machine-specific rules in `~/nexus/workspace/rules/local.md` and `~/nexus/workspace/rules/local/`.

## Workflow

### 1. Resolve the request and check scope

Use the arguments passed to `/add-rule` when present. When invoked with no arguments, extract the machine constraint, tool path, environment quirk, or user correction from the latest turns and failed commands of the current session. Handle updates and removals of existing local rules through the same workflow.

Confirm that the rule applies to this machine, cluster, OS, or local checkout. If it states a universal personal preference across all machines or a shared project rule, stop and ask whether to route it to `~/nexus/rules/global.md` or the project's tracked `AGENTS.md` instead.

### 2. Verify live machine facts

Run fast read-only checks such as `command -v`, `ls -ld`, `df -h`, `sinfo`, or environment variable lookups so every path, binary, partition, port, and quota in the draft reflects the live machine rather than a guess.

Reference environment variable names or credential file paths instead of writing secrets, API keys, tokens, or passwords. Never write secret values to any rule file.

### 3. Read current local rules and choose the tier

Read `~/nexus/workspace/rules/local.md` if it exists, plus any related file under `~/nexus/workspace/rules/local/`. Follow `../writing-for-agents/SKILL.md` for disclosure, co-location, and pruning.

- **Inline in `~/nexus/workspace/rules/local.md`.** Plain Markdown with no YAML frontmatter. Keep `local.md` at or below 35 lines under flat headings such as `## Compute`, `## Storage`, `## Tooling`, `## Network`, and `## Repos`. Inline one-line rules that govern general work or prevent immediate mistakes on any turn.
- **Disclosed in `~/nexus/workspace/rules/local/<topic>.md`.** Put command templates, partition or flag tables, procedures over three lines, and machine-local notes for one project into `~/nexus/workspace/rules/local/<topic>.md`, naming per-project files `repo-<name>.md`. Add one context pointer in `local.md` whose opening words name the trigger actions or repo path and point to `~/nexus/workspace/rules/local/<topic>.md`.
- **Co-locate and prune.** Merge new content into the matching heading and bullet rather than appending at the bottom. Update superseded paths or limits in place and delete obsolete lines. If adding a bullet pushes one conditional topic past three bullets in `local.md`, extract that topic into `~/nexus/workspace/rules/local/<topic>.md` behind one context pointer in the same proposal.

### 4. Draft for compliance and token economy

State the positive command, flag, or path first. Use prohibition only for hard guardrails, paired in the same bullet with what to run or where to write instead.

Replace vague prose with exact paths, environment variables, flags, and numbers. Cut preamble, rationale paragraphs, hedging, and facts an agent already gets from one obvious config read without hitting a failure.

Match this layout when drafting `~/nexus/workspace/rules/local.md`:

```markdown
## Compute

- Run builds, tests, and training jobs via `srun` or `sbatch`, never directly on the login node.
- Before submitting Slurm jobs, picking partitions, or requesting GPUs, read `~/nexus/workspace/rules/local/slurm.md`.

## Storage

- Write datasets, caches, and checkpoints to `/scratch/$USER` where quota is 5 TB, never under `$HOME` which caps at 50 GB.

## Repos

- When working in `~/nexus/workspace/repos/my-project`, read `~/nexus/workspace/rules/local/repo-my-project.md` for local mounts and ports.
```

### 5. Present the diff and wait for approval

Show the exact unified diff for `~/nexus/workspace/rules/local.md` and every `~/nexus/workspace/rules/local/<topic>.md` file, along with the resulting line count of `local.md`.

Stop and wait for explicit user approval before creating, editing, or deleting any file.

### 6. Write and verify links

Once approved, create `~/nexus/workspace/rules/` or `~/nexus/workspace/rules/local/` if needed and write the approved changes.

Check that `~/.claude/rules/nexus-local.md` exists when `~/.claude` is present and `~/.gemini/config/rules/nexus-local.md` exists when `~/.gemini/config` is present. If either link is missing, tell the user to run `./install.sh` from `~/nexus`.
