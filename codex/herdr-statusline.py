#!/usr/bin/env python3
"""Compact herdr footer for Codex's experimental custom status line."""

import json
import os
import subprocess
import sys
import time
from pathlib import Path


URI = "ui://herdr-statusline/footer"
TOOL = {
    "name": "statusline",
    "title": "herdr status",
    "description": "Compact Claude-style status for Codex in herdr.",
    "inputSchema": {"type": "object", "properties": {}},
    "_meta": {"openai/ui": {"entrypoints": [{"type": "statusline", "resourceUri": URI}]}},
}
# Same xterm 256-color values as Claude's 203 208 220 114 80 75 141 211 179 109.
PALETTE = ["#ff5f5f", "#ff8700", "#ffd700", "#87d787", "#5fd7d7",
           "#5fafff", "#af87ff", "#ff87af", "#d7af5f", "#87afaf"]
_cache = {}
_read_deadline = 0.0


def command(args, *, cwd=None, timeout=0.12):
    # Codex allows one second per read. Keep all subprocesses within one budget.
    remaining = _read_deadline - time.monotonic()
    if remaining <= 0.02:
        return ""
    try:
        return subprocess.run(args, cwd=cwd, capture_output=True, text=True,
                              timeout=min(timeout, remaining), check=True).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def cached(key, seconds, get):
    old = _cache.get(key)
    if old and time.monotonic() - old[0] < seconds:
        return old[1]
    value = get()
    _cache[key] = (time.monotonic(), value)
    return value


def herdr_location():
    pane = os.environ.get("HERDR_PANE_ID", "")
    if os.environ.get("HERDR_ENV") != "1":
        return "", ""

    # Some Codex launch paths preserve HERDR_ENV but drop the pane ID. Ask herdr
    # for the calling pane before giving up on the chip and workspace/tab.
    if not pane:
        try:
            current = json.loads(command(["herdr", "pane", "current", "--current"]))
            pane = current["result"]["pane"]["pane_id"]
        except (ValueError, KeyError, TypeError):
            return "", ""

    def get():
        try:
            pane_data = json.loads(command(["herdr", "pane", "get", pane]))["result"]["pane"]
            ws_id, tab_id = pane_data["workspace_id"], pane_data["tab_id"]
            ws = json.loads(command(["herdr", "workspace", "get", str(ws_id)]))["result"]["workspace"]["label"]
            tab = json.loads(command(["herdr", "tab", "get", str(tab_id)]))["result"]["tab"]["label"]
            return f"{ws}/{tab}"
        except (ValueError, KeyError, TypeError):
            return ""

    # Python's hash is randomized per process; use the POSIX cksum value like Claude's script.
    try:
        crc = subprocess.run(["cksum"], input=pane, capture_output=True, text=True,
                             timeout=min(0.08, max(0.01, _read_deadline - time.monotonic())),
                             check=True).stdout.split()[0]
        color = PALETTE[int(crc) % len(PALETTE)]
    except (OSError, ValueError, IndexError, subprocess.SubprocessError):
        color = PALETTE[0]
    return color, cached(("herdr", pane), 3, get)


def short_dir(cwd):
    home = str(Path.home())
    if cwd == home or cwd.startswith(home + os.sep):
        cwd = "~" + cwd[len(home):]
    parts = cwd.split("/")
    if len(parts) > 4:
        return parts[0] + "/…/" + "/".join(parts[-3:])
    return cwd


def reset_text(epoch):
    if epoch is None:
        return ""
    seconds = max(0, int(epoch - time.time()))
    if not seconds:
        return ""
    days, rest = divmod(seconds, 86400)
    hours, rest = divmod(rest, 3600)
    minutes = rest // 60
    if days:
        return f"({days}d{hours}h)"
    if hours:
        return f"({hours}h{minutes}m)"
    return f"({minutes}m)"


def rate_window(account, minutes):
    for snapshot in account.get("rate_limits", []):
        for window in (snapshot.get("primary_limit"), snapshot.get("secondary_limit")):
            if window and window.get("window_minutes") == minutes:
                return window
    return None


def text(value, color=None, bold=False):
    props = {}
    if color:
        props["color"] = color
    if bold:
        props["weight"] = "bold"
    return {"type": "text", "props": props, "children": [str(value)]}


def line(items):
    children = []
    for item in items:
        if children:
            children.append("  ")
        children.append(item)
    return {"type": "text", "props": {"preserveWhitespace": True}, "children": children}


def pr_text(cwd, branch):
    if not branch:
        return ""

    def get():
        try:
            data = json.loads(command(["gh", "pr", "view", "--json", "number,reviewDecision"],
                                      cwd=cwd, timeout=0.18))
            number = data.get("number")
            review = (data.get("reviewDecision") or "").lower()
            return f"#{number}" + (f" {review}" if review else "") if number else ""
        except (ValueError, TypeError):
            return ""

    return cached(("pr", cwd, branch), 60, get)


def render(state):
    global _read_deadline
    _read_deadline = time.monotonic() + 0.55
    thread = state.get("thread") or {}
    account = state.get("account") or {}
    model = thread.get("model") or {}
    usage = thread.get("usage") or {}
    context = usage.get("context") or {}
    cwd = (thread.get("workspace") or {}).get("cwd") or os.getcwd()
    branch = cached(("branch", cwd), 3,
                    lambda: command(["git", "-C", cwd, "branch", "--show-current"]))
    chip, location = herdr_location()

    first = [text("Horang 🐯", "#f9e2af")]
    if chip:
        first.append(text("●", chip))
    if location:
        first.append(text(location, "#9a9aa4"))
    first.append(text(short_dir(cwd), "#89b4fa"))
    if branch:
        first.append(text(branch, "#cba6f7"))
    if pr := pr_text(cwd, branch):
        first.append(text(pr, "#f9e2af"))
    if thread.get("name"):
        first.append(text(thread["name"], bold=True))

    model_name = model.get("display_name") or model.get("id") or "Codex"
    effort = model.get("reasoning_level") or ""
    second = [text(model_name + ("·" + effort if effort else ""), "#a6e3a1")]
    used = context.get("used_percentage")
    if used is not None:
        used = round(used)
        second.append(text(f"ctx {used}%", "red" if used >= 90 else
                          "yellow" if used >= 80 else "cyan"))
    for label, minutes in (("5h", 300), ("7d", 10080)):
        window = rate_window(account, minutes)
        if window and window.get("used_percent") is not None:
            left = round(100 - window["used_percent"])
            suffix = reset_text(window.get("resets_at"))
            second.append(text(f"{label} {left}%{suffix}", "red" if left <= 10 else
                              "yellow" if left <= 20 else "magenta"))

    return {"type": "col", "props": {"gap": 0}, "children":
            [line(first), line(second)]}


def respond(method, params):
    if method == "initialize":
        return {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}, "resources": {}},
                "serverInfo": {"name": "herdr-statusline", "version": "1.0"}}
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [TOOL]}
    if method == "tools/call":
        if params.get("name") != TOOL["name"]:
            raise ValueError("Unknown tool")
        return {"content": [{"type": "text", "text": URI}]}
    if method == "resources/list":
        return {"resources": [{"name": "footer", "uri": URI, "mimeType": "application/json"}]}
    if method == "resources/templates/list":
        return {"resourceTemplates": []}
    if method == "resources/read":
        if params.get("uri") != URI:
            raise ValueError("Unknown resource")
        state = (params.get("_meta") or {}).get("com.openai/codex-statusline-state") or {}
        return {"contents": [{"uri": URI, "mimeType": "application/json",
                              "text": json.dumps(render(state), ensure_ascii=False)}]}
    raise KeyError(method)


def main():
    for line in sys.stdin.buffer:
        reply = {"jsonrpc": "2.0", "id": None}
        try:
            request = json.loads(line)
            if not isinstance(request, dict) or not isinstance(request.get("method"), str):
                reply["error"] = {"code": -32600, "message": "Invalid request"}
            elif "id" not in request:
                continue
            else:
                reply["id"] = request["id"]
                reply["result"] = respond(request["method"], request.get("params") or {})
        except json.JSONDecodeError:
            reply["error"] = {"code": -32700, "message": "Parse error"}
        except KeyError:
            reply["error"] = {"code": -32601, "message": "Method not found"}
        except (TypeError, ValueError, AttributeError):
            reply["error"] = {"code": -32602, "message": "Invalid parameters"}
        print(json.dumps(reply, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
