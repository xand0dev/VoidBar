#!/usr/bin/python3
"""Agent activity feed for VoidBar's "Agents" tab.

Registered as a hook in Claude Code (CLI and desktop app) and Codex. Reads the
hook JSON on stdin and appends one compact line to

    ~/Library/Application Support/VoidBar/agents/events.jsonl

Usage: agent-events.py <source>   (claude-cli | claude-app | codex)

Never blocks the agent: prints nothing, swallows every error, always exits 0.
Only short, redacted summaries are kept: no file contents, no tool output,
no assistant messages.
"""
import json
import os
import re
import sys
import time

FEED_DIR = os.path.expanduser("~/Library/Application Support/VoidBar/agents")
FEED = os.path.join(FEED_DIR, "events.jsonl")
MAX_BYTES = 2 * 1024 * 1024   # trim once the feed passes 2 MB ...
KEEP_BYTES = 512 * 1024       # ... down to the newest 512 KB
VERSION = 1

SECRET_PATTERNS = [
    (re.compile(r"(?i)\b(bearer)\s+[A-Za-z0-9._~+/=-]+"), r"\1 •••"),
    (re.compile(r"(?i)\b([A-Z0-9_]*(?:api[_-]?key|token|secret|passw(?:or)?d|auth)[A-Z0-9_]*)\s*([=:])\s*\S+"), r"\1\2•••"),
    (re.compile(r"\b(?:sk|pk|rk)-[A-Za-z0-9_-]{8,}"), "•••"),
    (re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{10,}|\bgithub_pat_[A-Za-z0-9_]{10,}"), "•••"),
    (re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{8,}"), "•••"),
    (re.compile(r"\bAKIA[0-9A-Z]{16}\b"), "•••"),
    (re.compile(r"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+"), "•••"),
    (re.compile(r"://[^/\s:@]+:[^/\s@]+@"), "://•••@"),
]


# Prompts the agent injects on its own: results of background subagents and
# shells come back wrapped like this.
AUTOMATED_PROMPT = re.compile(r"\s*<([\w-]*-notification|local-command-stdout|local-command-caveat)\b")

TAG_BLOCK = re.compile(r"<([A-Za-z][\w-]*)(?:\s[^>]*)?>.*?</\1>", re.S)


def redact(text):
    for pattern, replacement in SECRET_PATTERNS:
        text = pattern.sub(replacement, text)
    return text


def short(text, limit=100):
    """One line, redacted, cut to `limit` characters."""
    if not isinstance(text, str):
        return None
    text = " ".join(text.split())
    if not text:
        return None
    text = redact(text)
    return text if len(text) <= limit else text[: limit - 1] + "…"


def first_line(prompt, limit=120):
    """The first line of a prompt that reads like the user's own words."""
    if not isinstance(prompt, str):
        return None
    # Drop whole injected blocks (<system-reminder>…</system-reminder> and the
    # like), which can span lines, before looking for the user's own words.
    prompt = TAG_BLOCK.sub("", prompt)
    for line in prompt.splitlines():
        line = line.strip()
        # Skip injected wrappers such as <system-reminder> or <command-name>.
        if line and not line.startswith("<"):
            return short(line, limit)
    return None


def base(path):
    return os.path.basename(str(path).rstrip("/")) if path else None


def tool_summary(name, data):
    """A few words about what the tool is doing; never file contents."""
    tool_input = data.get("tool_input")
    if not isinstance(tool_input, dict):
        tool_input = {}
    if name in ("Bash", "shell", "exec_command", "local_shell", "BashOutput"):
        desc = tool_input.get("description")
        if desc:
            return short(desc, 80)
        cmd = tool_input.get("command") or tool_input.get("cmd")
        if isinstance(cmd, list):
            cmd = " ".join(str(c) for c in cmd)
        return short(cmd, 80)
    if name in ("Read", "Edit", "Write", "MultiEdit", "NotebookEdit", "NotebookRead"):
        return base(tool_input.get("file_path") or tool_input.get("notebook_path"))
    if name == "apply_patch":
        text = tool_input.get("input") or tool_input.get("patch") or tool_input.get("command") or ""
        if isinstance(text, list):
            text = "\n".join(str(t) for t in text)
        files = re.findall(r"^\*\*\* (?:Add|Update|Delete) File: (.+)$", str(text), re.M)
        return short(", ".join(base(f) for f in files[:3]), 80) if files else None
    if name in ("Grep", "Glob"):
        return short(tool_input.get("pattern"), 60)
    if name in ("Task", "Agent"):
        return short(tool_input.get("description") or tool_input.get("prompt"), 80)
    if name == "WebFetch":
        match = re.match(r"https?://([^/]+)", str(tool_input.get("url") or ""))
        return match.group(1) if match else None
    if name == "WebSearch":
        return short(tool_input.get("query"), 60)
    if name == "TodoWrite":
        todos = tool_input.get("todos")
        if isinstance(todos, list):
            active = [t for t in todos if isinstance(t, dict) and t.get("status") == "in_progress"]
            if active:
                return short(active[0].get("activeForm") or active[0].get("content"), 80)
    if name == "Skill":
        return short(tool_input.get("skill"), 60)
    return None


def build(source, data):
    event = data.get("hook_event_name") or ""
    cwd = data.get("cwd") or ""
    out = {
        "v": VERSION,
        "ts": round(time.time(), 3),
        "src": source,
        "sid": str(data.get("session_id") or ""),
        "ev": event,
        "cwd": cwd,
        "proj": base(cwd),
    }
    agent_id = data.get("agent_id")
    if agent_id:
        out["aid"] = str(agent_id)
        if data.get("agent_type"):
            out["atype"] = str(data.get("agent_type"))
    tool = data.get("tool_name")
    if tool and event in ("PreToolUse", "PostToolUse", "PermissionRequest", "PostToolUseFailure"):
        out["tool"] = str(tool)
        summary = tool_summary(str(tool), data)
        if summary:
            out["sum"] = summary
        if tool in ("Task", "Agent"):
            tool_input = data.get("tool_input") or {}
            if isinstance(tool_input, dict) and tool_input.get("subagent_type"):
                out["sub"] = str(tool_input["subagent_type"])[:40]
    if data.get("tool_use_id"):
        out["tuid"] = str(data["tool_use_id"])[:64]
    if event == "UserPromptSubmit":
        prompt = data.get("prompt")
        if isinstance(prompt, str) and AUTOMATED_PROMPT.match(prompt):
            # A background agent or shell reporting back, not the user asking
            # for something new: the task stays what it was.
            out["auto"] = 1
        else:
            task = first_line(prompt)
            if task:
                out["task"] = task
    elif event == "Notification":
        kind = data.get("notification_type")
        if kind:
            out["ntype"] = str(kind)[:40]
        msg = short(data.get("message"), 100)
        if msg:
            out["msg"] = msg
    elif event == "SessionStart":
        if data.get("source"):
            out["how"] = str(data["source"])[:20]
        if data.get("model"):
            model = data["model"]
            out["model"] = str(model.get("id") if isinstance(model, dict) else model)[:40]
    elif event == "SessionEnd":
        if data.get("reason"):
            out["how"] = str(data["reason"])[:20]
    elif event == "StopFailure":
        if data.get("error_type") or data.get("error"):
            out["msg"] = short(str(data.get("error_type") or data.get("error")), 80)
    return out


def append(line):
    os.makedirs(FEED_DIR, mode=0o700, exist_ok=True)
    fd = os.open(FEED, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
    try:
        os.write(fd, line)
        size = os.fstat(fd).st_size
    finally:
        os.close(fd)
    if size > MAX_BYTES:
        trim()


def trim():
    """Keep the newest lines. One writer trims; the others skip."""
    import fcntl
    lock_path = FEED + ".lock"
    lock = os.open(lock_path, os.O_WRONLY | os.O_CREAT, 0o600)
    try:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return
        with open(FEED, "rb") as handle:
            handle.seek(0, os.SEEK_END)
            size = handle.tell()
            if size <= MAX_BYTES:
                return
            handle.seek(size - KEEP_BYTES)
            tail = handle.read()
        cut = tail.find(b"\n")
        tail = tail[cut + 1:] if cut >= 0 else b""
        tmp = FEED + ".tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        try:
            os.write(fd, tail)
        finally:
            os.close(fd)
        os.replace(tmp, FEED)
    finally:
        os.close(lock)


def main():
    source = sys.argv[1] if len(sys.argv) > 1 else "claude-cli"
    try:
        raw = sys.stdin.buffer.read(4 * 1024 * 1024)
        data = json.loads(raw.decode("utf-8", "replace") or "{}")
        if not isinstance(data, dict) or not data.get("hook_event_name"):
            return
        record = build(source, data)
        append((json.dumps(record, ensure_ascii=False, separators=(",", ":")) + "\n").encode("utf-8"))
    except Exception:
        pass


if __name__ == "__main__":
    main()
    sys.exit(0)
