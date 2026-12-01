# Nexus workspace

Project repos are cloned in `~/nexus/workspace/repos/<name>`, each its own git repo. `~/nexus/workspace/` is gitignored and also holds `handoffs/` and `rules/local.md`. Shared rules, skills, subagents, hooks, and CLI tools live in `~/nexus` and reach sessions through `~/.gemini/config`. Never copy them into a project; edit them in `~/nexus`.

- In `~/nexus/workspace/repos/<name>`, stay in that repo. Its own `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, and `README.md` describe it. Touch other repos only when asked.
- Search from the narrowest folder. A search from the `~/nexus` root skips `workspace/` via `.gitignore`. To locate a project, read `~/nexus/workspace/repos/INDEX.md` if present, or run `ls ~/nexus/workspace/repos/`.
- Nexus and each project commit separately. Run `git` in the repo you changed.

# Delegation

When spawning `research` subagents to explore codebases, pass `Model: "flash_lite"`.

Whenever asked to carry out a task, break it down into smaller scoped tasks and delegate them using `invoke_subagent` (passing `Model: "flash"` or using the `implementer`, `reviewer`, `test-runner`, and `comment-sicko` subagents) to reduce context window usage. If the task is small enough, complete it yourself. When briefing a subagent, name only tools in its agent file (native set: `read_file`, `edit_file`, `write_file`, `run_command`, `manage_task`; see `~/nexus/antigravity/agents/*.md`), and give read-only reviewers the absolute path of every file to read. When you delegate, ask the subagent to return a concise summary of the result with relevant paths and diffs so you can review the work before reporting to me. Spawn multiple subagents in parallel only when goals and context justify it.

A subagent's final text reply reaches its parent automatically: when the subagent goes idle, the parent gets a system message carrying that reply. Tell subagents to put the whole report in their final reply, so it also stays in their transcript for audit, and not to use `send_message` for it. Do not spawn readiness probes. After spawning, wait until every subagent has reported, without writing a status line per completion.

# Context handoff

At 150k tokens in a main session with unfinished work (not a subagent), read `~/.gemini/config/skills/handoff/SKILL.md`, write the handoff file, and stop so the user can start a fresh session (`/new` with the `SessionStart` hook, or `agy -i`). Do not spawn a nested `agy` subprocess inside your own terminal; for attachable background `agy` sessions (such as `/unattended-run`), follow the `bg-session` skill (`rex` + `agy -i`).

@[Global instructions](~/.gemini/config/nexus-global.md)

@[Unslop rules](~/.gemini/config/skills/unslop/SKILL.md)
