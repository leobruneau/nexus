#!/usr/bin/env bash
# SessionStart hook for Claude Code and Antigravity CLI.
# If a handoff is pending for this project, rename it to .md.done (and mark any
# older stale .md files .done so they do not leak) and point the fresh session
# at the newest handoff file.
set -uo pipefail

exec python3 -c '
import json
import os
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote, urlparse

raw = "" if sys.stdin.isatty() else sys.stdin.read().strip()
payload = {}
if raw:
    try:
        parsed = json.loads(raw)
        if isinstance(parsed, dict):
            payload = parsed
    except json.JSONDecodeError:
        payload = {}

is_agy = "conversationId" in payload or "workspacePaths" in payload
cwd = payload.get("cwd")
if not cwd:
    ws = payload.get("workspacePaths") or []
    if isinstance(ws, list) and ws:
        cwd = ws[0]
if not cwd:
    cwd = os.getcwd()

if isinstance(cwd, str) and cwd.startswith("file://"):
    cwd = unquote(urlparse(cwd).path)
if isinstance(cwd, str) and len(cwd) > 1:
    cwd = cwd.rstrip("/")

# Slug comes from the main checkout root so a worktree shares its main
# checkout handoffs; the cwd slug is also searched for older handoffs.
cwd_slug = cwd.replace("/", "-")
slug = cwd_slug
try:
    res = subprocess.run(
        ["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
        cwd=cwd, capture_output=True, text=True,
    )
    common_dir = res.stdout.strip()
    if res.returncode == 0 and common_dir.endswith("/.git"):
        slug = str(Path(common_dir).parent).replace("/", "-")
except (OSError, ValueError):
    pass
slugs = (slug,) if slug == cwd_slug else (slug, cwd_slug)

nexus_root = Path.home() / "nexus"
if len(sys.argv) > 1 and sys.argv[1]:
    script_path = Path(sys.argv[1]).resolve()
    if len(script_path.parents) > 3 and script_path.parents[2].name == "skills":
        nexus_root = script_path.parents[3]
workspace_handoffs_root = nexus_root / "workspace" / "handoffs"
repos_handoffs_root = nexus_root / "repos" / "handoffs"

env_handoff_dir = os.environ.get("NEXUS_HANDOFF_DIR")
if env_handoff_dir:
    roots = (Path(env_handoff_dir),)
else:
    legacy_shared_root = (
        Path(os.environ.get("NEXUS_DATA_DIR") or (Path.home() / ".local" / "share" / "nexus"))
        / "handoffs"
    )
    claude_root = (
        Path(os.environ.get("CLAUDE_CONFIG_DIR") or (Path.home() / ".claude"))
        / "handoffs"
    )
    roots = (workspace_handoffs_root, repos_handoffs_root, legacy_shared_root, claude_root)

candidates = []
seen = set()
for root in roots:
    for s in slugs:
        d = root / s
        if d.is_dir():
            for p in d.glob("*.md"):
                try:
                    real = p.resolve()
                    if real in seen or not p.is_file():
                        continue
                    mtime = p.stat().st_mtime
                except OSError:
                    continue
                seen.add(real)
                candidates.append((mtime, p))

if not candidates:
    if is_agy:
        print("{}")
    sys.exit(0)

candidates.sort(key=lambda item: item[0], reverse=True)
newest = candidates[0][1]
newest_done = newest.with_name(newest.name + ".done")

try:
    os.replace(newest, newest_done)
except OSError:
    if is_agy:
        print("{}")
    sys.exit(0)

for _, stale in candidates[1:]:
    try:
        os.replace(stale, stale.with_name(stale.name + ".done"))
    except OSError:
        pass

msg = (
    "A handoff was left for you by the previous session.\n"
    "Before doing anything else, read it IN FULL:\n\n"
    f"    {newest_done}\n\n"
    "Treat it as the current task state and continue from its \"Next action\"."
)

if is_agy:
    print(json.dumps({
        "injectSteps": [{
            "systemMessage": {
                "systemMessage": msg,
            }
        }]
    }))
else:
    print(msg)
' "${BASH_SOURCE[0]}"
