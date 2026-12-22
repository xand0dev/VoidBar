#!/usr/bin/python3
"""Registers agent-events.py as a hook in Claude Code and Codex, or removes it.

Usage: setup-hooks.py status|install|remove [--home DIR]

Finds the configuration folders on this Mac, adds one entry per event next to
whatever hooks are already there, and prints the result as JSON. Files are
edited in place of their symlink target, written atomically, and copied to
<file>.voidbar-backup before each change. A file that is not valid JSON is
reported and left alone.
"""
import argparse
import glob
import json
import os
import re
import shlex
import shutil
import sys
import tempfile

CLAUDE_EVENTS = [
    "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
    "Notification", "SubagentStart", "SubagentStop", "Stop", "StopFailure", "SessionEnd",
]
CODEX_EVENTS = [
    "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PermissionRequest",
    "SubagentStart", "SubagentStop", "Stop", "SessionEnd",
]
SCRIPT = "agent-events.py"
HERE = os.path.dirname(os.path.abspath(__file__))


class Unusable(Exception):
    pass


def installed_script(home):
    return os.path.join(home, "Library/Application Support/VoidBar/hooks", SCRIPT)


def targets(home):
    """(source, settings file, events) for every tool found on this Mac."""
    found = []
    if os.path.isdir(os.path.join(home, ".claude")):
        found.append(("claude-cli", os.path.join(home, ".claude/settings.json"), CLAUDE_EVENTS))
    # Other configuration folders: a second terminal profile, or a second
    # copy of the desktop app.
    for source, pattern in (("claude-cli", ".claude[-_]*"),
                            ("claude-app", "Library/Application Support/*/.claude")):
        for folder in sorted(glob.glob(os.path.join(glob.escape(home), pattern))):
            if any(os.path.exists(os.path.join(folder, name)) for name in ("settings.json", ".claude.json")):
                found.append((source, os.path.join(folder, "settings.json"), CLAUDE_EVENTS))
    if os.path.isdir(os.path.join(home, ".codex")):
        found.append(("codex", os.path.join(home, ".codex/hooks.json"), CODEX_EVENTS))
    return found


def load(path):
    try:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
    except FileNotFoundError:
        return {}, ""
    except (OSError, UnicodeDecodeError):
        raise Unusable("unreadable")
    if not text.strip():
        return {}, text
    try:
        config = json.loads(text)
    except ValueError:
        raise Unusable("invalid")
    hooks = config.get("hooks", {}) if isinstance(config, dict) else None
    if not isinstance(hooks, dict) or not all(isinstance(groups, list) for groups in hooks.values()):
        raise Unusable("invalid")
    return config, text


def save(path, config, text):
    path = os.path.realpath(path)  # keep a symlinked dotfile a symlink
    indent = re.search(r"^([ \t]+)\S", text, re.M)
    body = json.dumps(config, ensure_ascii=False, indent=indent.group(1) if indent else 2)
    exists = os.path.exists(path)
    if exists:
        shutil.copy2(path, path + ".voidbar-backup")
    fd, temporary = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".voidbar-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(body + "\n")
        if exists:
            shutil.copymode(path, temporary)
        os.replace(temporary, path)
    except BaseException:
        os.unlink(temporary)
        raise


def script_path(hook):
    """The agent-events.py a hook runs, or None when the hook is not ours."""
    command = hook.get("command") if isinstance(hook, dict) else None
    if not isinstance(command, str) or SCRIPT not in command:
        return None
    try:
        words = shlex.split(command)
    except ValueError:
        return None
    return next((word for word in words if os.path.basename(word) == SCRIPT), None)


def runs(hook, home):
    """Whether it is ours and its script is there at all."""
    path = script_path(hook)
    if path is None:
        return False
    if path.startswith("~/"):
        path = os.path.join(home, path[2:])
    return os.path.isfile(path.replace("${HOME}", home).replace("$HOME", home))


def works(hook, home):
    """Whether it runs the copy that VoidBar keeps up to date."""
    return script_path(hook) == installed_script(home) and runs(hook, home)


def hooks_in(groups):
    for group in groups:
        if isinstance(group, dict) and isinstance(group.get("hooks"), list):
            yield from group["hooks"]


def strip(config, drop):
    """Removes the hooks `drop` picks, and only the groups that empties."""
    hooks = config.get("hooks", {})
    changed = False
    for event in list(hooks):
        kept = []
        for group in hooks[event]:
            inner = group.get("hooks") if isinstance(group, dict) else None
            if isinstance(inner, list) and any(drop(hook) for hook in inner):
                changed = True
                group["hooks"] = [hook for hook in inner if not drop(hook)]
                if not group["hooks"]:
                    continue
            kept.append(group)
        if kept or not hooks[event]:
            hooks[event] = kept
        else:
            del hooks[event]
    if changed and not hooks:
        del config["hooks"]
    return changed


def state(config, events, home):
    hooks = config.get("hooks", {})
    count = sum(any(works(hook, home) for hook in hooks_in(hooks.get(event, []))) for event in events)
    if count == len(events):
        return "installed"
    ours = any(runs(hook, home) for groups in hooks.values() for hook in hooks_in(groups))
    return "partial" if ours else "missing"


def install(config, source, events, home):
    changed = strip(config, lambda hook: script_path(hook) is not None and not works(hook, home))
    hooks = config.setdefault("hooks", {})
    # "|| true": should the script ever go missing, Python would exit with 2,
    # which Claude Code reads as "block this tool call".
    command = "/usr/bin/python3 %s %s || true" % (shlex.quote(installed_script(home)), source)
    for event in events:
        groups = hooks.setdefault(event, [])
        if not any(works(hook, home) for hook in hooks_in(groups)):
            # A permission waits for a person; the rest only write a line.
            waits = event == "PermissionRequest" and source != "codex"
            timeout = 3600 if waits else 3 if event == "SessionEnd" else 5
            groups.append({"hooks": [{"type": "command", "command": command, "timeout": timeout}]})
            changed = True
    return changed


def copy_script(home):
    destination = installed_script(home)
    os.makedirs(os.path.dirname(destination), mode=0o700, exist_ok=True)
    temporary = destination + ".tmp"
    shutil.copyfile(os.path.join(HERE, SCRIPT), temporary)
    os.chmod(temporary, 0o700)
    os.replace(temporary, destination)


def main():
    parser = argparse.ArgumentParser(description="Set up VoidBar's agent hooks.")
    parser.add_argument("action", choices=["status", "install", "remove"])
    parser.add_argument("--home", default=os.path.expanduser("~"))
    options = parser.parse_args()
    home = os.path.abspath(options.home)
    found = targets(home)

    # An update of VoidBar brings its script along. After "remove" the script
    # stays: sessions that are still running keep calling it.
    if (options.action == "install" and found) or os.path.exists(installed_script(home)):
        copy_script(home)

    report = []
    for source, path, events in found:
        entry = {"source": source, "path": path}
        try:
            config, text = load(path)
            if options.action == "install":
                changed = install(config, source, events, home)
            elif options.action == "remove":
                changed = strip(config, lambda hook: script_path(hook) is not None)
            else:
                changed = False
            if changed:
                save(path, config, text)
            entry["state"] = state(config, events, home)
        except Unusable as problem:
            entry["state"] = str(problem)
        except OSError:
            entry["state"] = "unwritable"
        report.append(entry)
    print(json.dumps({"targets": report}, ensure_ascii=False))


if __name__ == "__main__":
    sys.exit(main())
