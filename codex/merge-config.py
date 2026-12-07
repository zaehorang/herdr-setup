#!/usr/bin/env python3
"""Merge herdr's statusline keys into a Codex TOML config without touching other keys."""

import json
import re
import sys
import tomllib
from pathlib import Path


HEADER = re.compile(r"^\s*\[([^]]+)\]\s*(?:#.*)?$")
FALLBACK = ["model-with-reasoning", "context-used", "five-hour-limit",
            "weekly-limit", "current-dir", "git-branch", "pull-request-number"]


def set_key(lines, section, key, value):
    header = f"[{section}]"
    start = next((i for i, line in enumerate(lines) if line.strip() == header), None)
    if start is None:
        if lines and lines[-1].strip():
            lines.append("\n")
        lines.extend([header + "\n", f"{key} = {value}\n"])
        return lines
    end = next((i for i in range(start + 1, len(lines)) if HEADER.match(lines[i])), len(lines))
    match = re.compile(r"^\s*" + re.escape(key) + r"\s*=")
    found = next((i for i in range(start + 1, end) if match.match(lines[i])), None)
    if found is None:
        lines.insert(end, f"{key} = {value}\n")
    else:
        stop = found + 1
        if key == "status_line" and "[" in lines[found] and "]" not in lines[found]:
            while stop < end and "]" not in lines[stop]:
                stop += 1
            stop += 1
        lines[found:stop] = [f"{key} = {value}\n"]
    return lines


def main():
    config_path, provider_path = map(Path, sys.argv[1:3])
    original = config_path.read_text() if config_path.exists() else ""
    tomllib.loads(original)
    lines = original.splitlines(keepends=True)
    if lines and not lines[-1].endswith("\n"):
        lines[-1] += "\n"
    entries = [
        ("tui", "status_line", json.dumps(FALLBACK)),
        ("tui", "status_line_provider", '{ server = "herdr_statusline", tool = "statusline" }'),
        ("features", "tui_extensions_statusline", "true"),
        ("mcp_servers.herdr_statusline", "command", json.dumps(sys.executable)),
        ("mcp_servers.herdr_statusline", "args", json.dumps([str(provider_path)])),
    ]
    for section, key, value in entries:
        lines = set_key(lines, section, key, value)
    result = "".join(lines)
    tomllib.loads(result)
    sys.stdout.write(result)


if __name__ == "__main__":
    main()
