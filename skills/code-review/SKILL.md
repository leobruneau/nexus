---
name: code-review
description: "Review diff since a fixed point along Standards and Spec axes in parallel subagents. Use when reviewing a branch, PR, WIP changes, or \"review since X\"."
---

Two-axis review of the diff between `HEAD` and a fixed point the user supplies:

- **Standards**: does the code conform to this repo's documented coding standards and Nexus global code style rules?
- **Spec**: does the code faithfully implement the originating issue / spec?

Both axes run as **parallel read-only subagents** (in Claude Code or Antigravity CLI) so they don't pollute each other's context, then this skill aggregates their findings. Start every subagent with a fresh context window.

## Process

### 1. Pin the fixed point

Whatever the user said is the fixed point (a commit SHA, branch name, tag, `main`, `HEAD~5`, etc.). If they didn't specify one, ask for it.

Capture the diff command once: `git diff <fixed-point>...HEAD` (three-dot, so the comparison is against the merge-base). Also note the list of commits via `git log <fixed-point>..HEAD --oneline`.

Before going further, confirm the fixed point resolves (`git rev-parse <fixed-point>`) and the diff is non-empty. A bad ref or empty diff should fail here, not inside two parallel subagents.

### 2. Identify the spec source

Look for the originating spec, in this order:

1. Issue references in the commit messages (`#123`, `Closes #45`, GitLab `!67`, etc.), fetched via the repo's issue tracker CLI or tool if configured.
2. A path the user passed as an argument.
3. A spec file under `docs/`, `specs/`, or `.scratch/` matching the branch name or feature.
4. If nothing is found, ask the user where the spec is. If they say there isn't one, the **Spec** subagent will skip and report "no spec available".

### 3. Identify the standards sources

Search the repo for every file that documents how code should be written (`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `CODING_STANDARDS.md`, `CONTRIBUTING.md`, linter configs, etc.). When `CODING_STANDARDS.md` or `CONTRIBUTING.md` exists, it must be on the list.

Always include Nexus's global `# Code style` rules (`~/nexus/rules/global.md`, loaded as `nexus-global.md`), noting that repo-local standards and linters override them where they disagree.

On top of those documented standards, the Standards axis always carries the **smell baseline** below: a fixed set of Fowler code smells (_Refactoring_, ch.3) that applies even when a repo documents nothing. Two rules bind it:

- **The repo overrides.** A documented repo standard always wins; where it endorses something the baseline would flag, suppress the smell.
- **Always a judgement call.** Each smell is a labelled heuristic ("possible Feature Envy"), never a hard violation. Like any standard here, skip anything tooling already enforces.

Each smell lists what it is and how to fix it; match it against the diff:

- **Mysterious Name**: a function, variable, or type whose name doesn't reveal what it does or holds. Fix: rename it; if no honest name comes, the design is murky.
- **Duplicated Code**: the same logic shape appears in more than one hunk or file in the change. Fix: extract the shared shape and call it from both.
- **Feature Envy**: a method that reaches into another object's data more than its own. Fix: move the method onto the data it envies.
- **Data Clumps**: the same few fields or params keep travelling together (a type wanting to be born). Fix: bundle them into one type and pass that.
- **Primitive Obsession**: a primitive or string standing in for a domain concept that deserves its own type. Fix: give the concept its own small type.
- **Repeated Switches**: the same `switch`/`if`-cascade on the same type recurs across the change. Fix: replace with polymorphism, or one map both sites share.
- **Shotgun Surgery**: one logical change forces scattered edits across many files in the diff. Fix: gather what changes together into one module.
- **Divergent Change**: one file or module is edited for several unrelated reasons. Fix: split so each module changes for one reason.
- **Speculative Generality**: abstraction, parameters, or hooks added for needs the spec doesn't have. Fix: delete it and inline back until a real need shows.
- **Message Chains**: long `a.b().c().d()` navigation the caller shouldn't depend on. Fix: hide the walk behind one method on the first object.
- **Middle Man**: a class or function that mostly just delegates onward. Fix: cut it and call the real target direct.
- **Refused Bequest**: a subclass or implementer that ignores or overrides most of what it inherits. Fix: drop the inheritance and use composition.

### 4. Spawn both subagents in parallel

Issue both subagent calls together, in the foreground, using fresh read-only subagents in Claude Code or Antigravity CLI, and aggregate the reports they return.

**Standards subagent prompt** should include:

- The full diff command and commit list.
- The list of standards-source files you found in step 3 (including `~/nexus/rules/global.md` / `nexus-global.md`), **plus the smell baseline from step 3** pasted in full (the subagent has no other access to it).
- The brief: "Report, per file/hunk where relevant, (a) every place the diff violates a documented standard (repo standards or Nexus global `# Code style`): cite the standard (file + the rule); and (b) any baseline smell you spot: name it and quote the hunk. Distinguish hard violations from judgement calls: documented-standard breaches can be hard, but baseline smells are always judgement calls, and a documented repo standard overrides Nexus global style and the baseline. Skip anything tooling enforces. Under 400 words."

**Spec subagent prompt** should include:

- The diff command and commit list.
- The path or fetched contents of the spec.
- The brief: "Report: (a) requirements the spec asked for that are missing or partial; (b) behaviour in the diff that wasn't asked for (scope creep); (c) requirements that look implemented but where the implementation looks wrong. Quote the spec line for each finding. Under 400 words."

If the spec is missing, skip the Spec subagent and note this in the final report.

### 5. Aggregate

Present the two reports under `## Standards` and `## Spec` headings, verbatim or lightly cleaned. Do **not** merge or rerank findings, because the two axes are deliberately separate (see _Why two axes_).

End with a one-line summary: total findings per axis, and the worst issue _within each axis_ (if any). Don't pick a single winner across axes: that's the reranking the separation exists to prevent.

## Multi-PR mode

Use this when the user gives a list or range of PR numbers (for example `#44 to #51`, skipping closed ones). It replaces main steps 1, 2, and 4 per PR. Main steps 3 and 5 still apply.

- **A. Pin each PR.** Run `gh pr view <N> --json baseRefName,baseRefOid,headRefName,headRefOid,title,body` and `git fetch origin pull/<N>/head`. The diff is `git diff <baseRefOid>...<headRefOid>`, fixed for the whole round. In a stack, check that `baseRefName` is the previous PR's `headRefName`. If every PR targets `main` instead, use the previous PR's `headRefOid` as the base, or each diff repeats the lower PRs.
- **B. Collect earlier feedback.** Run `gh api --paginate repos/{owner}/{repo}/pulls/<N>/comments` for inline threads and `gh pr view <N> --json reviews,comments` for review bodies and states.
- **C. Pick a run folder.** Use `.scratch/code-review/<run>/` (a date or round number). Save each reviewer's report there as `pr-<N>.md`, so a later round or a resumed session reads the files instead of re-extracting threads.
- **D. Spawn one fresh read-only reviewer per PR**, in parallel, at the depth the user named (default high). One reviewer covering both axes is the exception to the two-subagent split, so a stack of PRs doesn't need twice as many subagents. It still writes the two sections separately. Brief each one with:

   > Review PR `<N>` (`<title>`) at the fixed diff `git diff <base>...<headRefOid>`. Spec: `<PR body and linked issues>`. Standards sources and smell baseline: `<from main step 3>`. Earlier review threads: `<threads>`; mark each as resolved, still open, or not applicable, and do not re-report resolved ones. Return a report with `## Standards` and `## Spec` sections as in main step 4, plus `## Earlier findings`. Cite every finding as `file:line` at `<headRefOid>`. Effort: `<depth>`. Under 400 words.

- **E. Verify before consolidating.** For each cited `file:line`, read it at `headRefOid` (`git show <headRefOid>:<file>`). Drop findings whose line or claim does not hold, and note the drop count per PR.
- **F. Consolidate** into one summary ordered by PR number, each PR with its Standards and Spec findings and the one-line summary from main step 5. Post to GitHub only if the user asks.

## Why two axes

A change can pass one axis and fail the other:

- Code that follows every standard but implements the wrong thing results in **Standards pass, Spec fail.**
- Code that does exactly what the issue asked but breaks the project's conventions results in **Spec pass, Standards fail.**

Reporting them separately stops one axis from masking the other.
