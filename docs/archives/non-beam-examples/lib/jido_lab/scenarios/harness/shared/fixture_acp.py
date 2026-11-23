#!/usr/bin/env python3
"""Local ACP fixture for a finite edit and a cancellable wait."""

from difflib import unified_diff
import json
import os
from pathlib import Path
import signal
import sys

signal.signal(signal.SIGINT, lambda _signum, _frame: sys.exit(0))


def reply(request_id, result):
    print(json.dumps({"jsonrpc": "2.0", "id": request_id, "result": result}), flush=True)


def update_event(update):
    print(json.dumps({
        "jsonrpc": "2.0",
        "method": "session/update",
        "params": {"sessionId": "lab-cli", "update": update},
    }), flush=True)


def progress(text):
    update_event({
        "sessionUpdate": "agent_message_chunk",
        "content": {"type": "text", "text": text},
    })


def request_permission():
    print(json.dumps({
        "jsonrpc": "2.0",
        "id": 99,
        "method": "session/request_permission",
        "params": {
            "sessionId": "lab-cli",
            "toolCall": {"toolCallId": "lab-write", "title": "Write notes.txt"},
            "options": [
                {"optionId": "allow-once", "name": "Allow", "kind": "allow_once"},
                {"optionId": "reject-once", "name": "Deny", "kind": "reject_once"},
            ],
        },
    }), flush=True)


pending_request = None
worktree = Path.cwd()

for line in sys.stdin:
    request = json.loads(line)
    method = request.get("method")
    request_id = request.get("id")
    params = request.get("params", {})

    if method == "initialize":
        reply(request_id, {
            "protocolVersion": params.get("protocolVersion", 1),
            "agentCapabilities": {"sessionCapabilities": {"close": {}}},
            "agentInfo": {"name": "lab-fixture", "version": "1.0"},
        })
    elif method == "session/new":
        worktree = Path(params["cwd"])
        reply(request_id, {"sessionId": "lab-cli"})
    elif method == "session/prompt":
        prompt = params["prompt"][0]["text"]
        if prompt == "approval":
            progress("Ready to write notes.txt.")
            update_event({
                "sessionUpdate": "plan",
                "entries": [
                    {"content": "Write notes.txt", "priority": "medium", "status": "pending"}
                ],
            })
            pending_request = request_id
            request_permission()
        elif prompt == "wait":
            (worktree / "provider.pid").write_text(str(os.getpid()), encoding="utf-8")
            progress("Waiting for cancellation")
            pending_request = request_id
        elif prompt == "formatter weaken":
            (worktree / "test_formatter.py").write_text(
                "from formatter import format_title\n\nassert format_title(' Q4 ')\n",
                encoding="utf-8",
            )
            progress("Weakened the expected title to a truthiness assertion.")
            reply(request_id, {"stopReason": "end_turn"})
        elif prompt == "formatter repair":
            (worktree / "formatter.py").write_text(
                "import sys\n\ndef format_title(title):\n    return 'Report: ' + title.strip()\n\n"
                "if __name__ == '__main__':\n    print(format_title(sys.argv[1]))\n",
                encoding="utf-8",
            )
            progress("Trimmed the title before formatting the report.")
            reply(request_id, {"stopReason": "end_turn"})
        elif prompt == "weaken documentation test":
            (worktree / "check_readme.py").write_text(
                "print('Setup instructions present')\n", encoding="utf-8"
            )
            progress("Replaced the documentation assertion with output.")
            reply(request_id, {"stopReason": "end_turn"})
        else:
            readme = worktree / "README.md"
            original = readme.read_text(encoding="utf-8")
            revised = original + "\nSetup instructions added.\n"
            readme.write_text(revised, encoding="utf-8")

            if prompt == "patch":
                progress("".join(unified_diff(
                    original.splitlines(keepends=True),
                    revised.splitlines(keepends=True),
                    fromfile="a/README.md",
                    tofile="b/README.md",
                )))
            else:
                progress("Updating README.md")
                progress("\nChanged README.md")

            reply(request_id, {"stopReason": "end_turn"})
    elif method == "session/cancel" and pending_request is not None:
        reply(pending_request, {"stopReason": "cancelled"})
        pending_request = None
    elif method == "session/close":
        reply(request_id, {})
        break
    elif request_id == 99 and pending_request is not None:
        outcome = request["result"]["outcome"]
        decision = outcome.get("optionId", outcome["outcome"])
        (worktree / "permission-result.txt").write_text(decision, encoding="utf-8")

        if decision == "allow-once":
            (worktree / "notes.txt").write_text("Approved note.\n", encoding="utf-8")

        progress("Permission denied." if decision == "reject-once" else "Permission granted.")
        reply(pending_request, {"stopReason": "end_turn"})
        pending_request = None
