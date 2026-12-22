#!/usr/bin/env python3
"""Murmur Bridge: lets the Murmur iPhone app talk to Claude Code on this Mac.

The phone sends what you said; this runs `claude -p` (signed in with your Claude
plan), keeps one running conversation with `--resume`, and sends the answer back.

Security:
- Listens on 127.0.0.1 only. Tailscale Serve makes it reachable over HTTPS from
  your own Tailscale devices, never from the internet.
- Every request needs the bearer token that install.sh created (owner-only file).
  The token, the conversation text and Claude's answers are never logged; the log
  holds only which tools Claude used, so you can see what it did.
- Claude has full use of this Mac except a short list of destructive commands
  (see DENIED_TOOLS). That list guards against mistakes, not against someone who
  holds your token: keep the token secret.

Standard library only, so there is nothing to install or keep updated.
"""

from __future__ import annotations

import hmac
import json
import os
import re
import subprocess
import sys
import threading
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HOME = Path(os.environ.get("MURMUR_BRIDGE_HOME",
                           Path.home() / "Library" / "Application Support" / "MurmurBridge"))
TOKEN_FILE = HOME / "token"
STATE_FILE = HOME / "state.json"
CONFIG_FILE = HOME / "config.json"
ACTIONS_LOG = HOME / "actions.log"

MAX_BODY = 32 * 1024
MAX_TEXT = 4000
MAX_WAIT = 55
JOB_TIMEOUT = 600
KEEP_JOBS = 20

SYSTEM_PROMPT = """\
You are Claude, reached by voice from the user's iPhone through the Murmur app. \
You run on the user's own Mac and may use it fully: files, apps, the calendar, \
the web, and any connectors you have. The message was dictated and may contain \
speech-recognition mistakes: work out what was meant. Your reply is shown for a \
few seconds in the iPhone's Dynamic Island, so answer in one to three short \
sentences of plain text with no Markdown, in the language of the message \
(usually Hebrew). When asked to do something, do it, then say in one sentence \
what you did. Before anything that cannot be undone or that reaches other \
people (sending a message or an email, deleting files, buying, posting), say \
exactly what you are about to do and wait for a yes in the next message.\
"""

# Refused even though everything else is allowed: a guard against misheard or
# misunderstood requests. Claude Code matches these as prefixes of the command.
DENIED_TOOLS = [
    "Bash(sudo:*)",
    "Bash(su:*)",
    "Bash(rm -rf:*)",
    "Bash(rm -fr:*)",
    "Bash(rm -r:*)",
    "Bash(diskutil:*)",
    "Bash(mkfs:*)",
    "Bash(dd:*)",
    "Bash(csrutil:*)",
    "Bash(security:*)",
    "Bash(shutdown:*)",
    "Bash(reboot:*)",
    "Bash(halt:*)",
    "Bash(git push --force:*)",
    "Bash(git push -f:*)",
]

CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f]")


def load_json(path: Path, default):
    try:
        return json.loads(path.read_text("utf-8"))
    except (OSError, ValueError):
        return default


def write_private(path: Path, text: str) -> None:
    """Writes a file only its owner can read."""
    tmp = path.with_suffix(path.suffix + ".tmp")
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def log_actions(actions: list[str]) -> None:
    if not actions:
        return
    stamp = time.strftime("%Y-%m-%d %H:%M:%S")
    fd = os.open(ACTIONS_LOG, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o600)
    with os.fdopen(fd, "a", encoding="utf-8") as f:
        for a in actions:
            f.write(f"{stamp}  {a}\n")


def log_error(message: str) -> None:
    """Goes to the LaunchAgent's log file. Never includes the token or the conversation."""
    print(time.strftime("%Y-%m-%d %H:%M:%S"), message, file=sys.stderr, flush=True)


def describe_tool(name: str, data: dict) -> str:
    """A one-line, human-readable summary of a tool Claude used."""
    if name.startswith("mcp__"):
        parts = [p for p in name[5:].split("__") if p]
        label = ": ".join(p.replace("_", " ") for p in parts)
    else:
        label = name
    detail = ""
    if isinstance(data, dict):
        for key in ("command", "description", "file_path", "path", "url", "query", "pattern"):
            if isinstance(data.get(key), str):
                detail = data[key]
                break
        else:
            for value in data.values():
                if isinstance(value, str):
                    detail = value
                    break
    detail = CONTROL.sub(" ", detail).replace("\n", " ").strip()
    if len(detail) > 100:
        detail = detail[:99] + "…"
    return f"{label}: {detail}" if detail else label


class Jobs:
    def __init__(self, config: dict):
        self.config = config
        self.lock = threading.Lock()
        self.jobs: dict[str, dict] = {}
        self.order: list[str] = []
        self.running: str | None = None

    def start(self, text: str, new: bool) -> dict | None:
        with self.lock:
            if self.running:
                return None
            job_id = uuid.uuid4().hex
            job = {"id": job_id, "status": "working", "answer": None, "actions": [],
                   "event": threading.Event(), "started": time.time()}
            self.jobs[job_id] = job
            self.order.append(job_id)
            while len(self.order) > KEEP_JOBS:
                self.jobs.pop(self.order.pop(0), None)
            self.running = job_id
        threading.Thread(target=self._run, args=(job, text, new), daemon=True).start()
        return job

    def get(self, job_id: str) -> dict | None:
        with self.lock:
            if job_id == "latest":
                return self.jobs.get(self.order[-1]) if self.order else None
            return self.jobs.get(job_id)

    def _command(self, session: str | None) -> list[str]:
        cmd = [self.config["claude"], "-p",
               "--output-format", "stream-json", "--verbose",
               "--permission-mode", "bypassPermissions",
               "--append-system-prompt", SYSTEM_PROMPT,
               "--disallowedTools", *DENIED_TOOLS]
        if self.config.get("model"):
            cmd += ["--model", self.config["model"]]
        if session:
            cmd += ["--resume", session]
        return cmd

    def _run(self, job: dict, text: str, new: bool) -> None:
        try:
            state = {} if new else load_json(STATE_FILE, {})
            answer, actions, session, ok = self._claude(text, state.get("session"))
            if not ok and state.get("session"):
                # The saved conversation may be gone (for example, cleaned up): start a new one.
                answer, actions, session, ok = self._claude(text, None)
            if session:
                write_private(STATE_FILE, json.dumps({"session": session}))
            log_actions(actions)
            job["actions"] = actions
            if ok and answer:
                job["answer"], job["status"] = answer, "done"
            else:
                job["answer"], job["status"] = None, "failed"
        except Exception as exc:  # never let one request take the bridge down
            log_error(f"job failed: {type(exc).__name__}")
            job["status"] = "failed"
        finally:
            with self.lock:
                self.running = None
            job["event"].set()

    def _claude(self, text: str, session: str | None):
        cwd = self.config.get("cwd") or str(Path.home())
        try:
            proc = subprocess.Popen(
                self._command(session), cwd=cwd, text=True, encoding="utf-8",
                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        except OSError as exc:
            log_error(f"cannot start claude: {type(exc).__name__}")
            return None, [], session, False

        timer = threading.Timer(JOB_TIMEOUT, proc.kill)
        timer.start()
        answer, actions, new_session, ok = None, [], session, False
        try:
            proc.stdin.write(text)
            proc.stdin.close()
            for line in proc.stdout:
                try:
                    event = json.loads(line)
                except ValueError:
                    continue
                if event.get("session_id"):
                    new_session = event["session_id"]
                kind = event.get("type")
                if kind == "assistant":
                    for item in (event.get("message") or {}).get("content") or []:
                        if isinstance(item, dict) and item.get("type") == "tool_use":
                            actions.append(describe_tool(str(item.get("name", "")), item.get("input") or {}))
                elif kind == "result":
                    ok = not event.get("is_error") and event.get("subtype") == "success"
                    answer = event.get("result") if isinstance(event.get("result"), str) else None
            err = proc.stderr.read()
            proc.wait()
            if proc.returncode != 0 and not ok:
                # stderr can hold paths and messages, not secrets: keep only its first line.
                first = err.strip().splitlines()[0][:200] if err.strip() else ""
                log_error(f"claude exited {proc.returncode}: {first}")
        finally:
            timer.cancel()
        return answer, actions, new_session, ok


def public(job: dict) -> dict:
    out = {"status": job["status"], "job": job["id"], "actions": job["actions"]}
    if job["status"] == "done":
        out["answer"] = job["answer"]
    return out


class Handler(BaseHTTPRequestHandler):
    server_version = "MurmurBridge"
    sys_version = ""
    token: bytes = b""
    jobs: Jobs
    failures: list[float] = []

    def log_message(self, *args):  # the default access log would record paths and addresses
        pass

    def _send(self, code: int, body: dict) -> None:
        data = json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def _authorized(self) -> bool:
        now = time.time()
        Handler.failures = [t for t in Handler.failures if now - t < 60]
        if len(Handler.failures) >= 10:
            time.sleep(2)  # slows down anyone guessing tokens
            return False
        header = self.headers.get("Authorization", "")
        given = header[7:].encode("utf-8") if header.startswith("Bearer ") else b""
        if given and hmac.compare_digest(given, self.token):
            return True
        Handler.failures.append(now)
        return False

    def _body(self) -> dict | None:
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return None
        if length <= 0 or length > MAX_BODY:
            return None
        try:
            body = json.loads(self.rfile.read(length).decode("utf-8"))
        except (ValueError, UnicodeDecodeError):
            return None
        return body if isinstance(body, dict) else None

    def do_GET(self):
        if not self._authorized():
            return self._send(401, {"error": "unauthorized"})
        if self.path == "/health":
            return self._send(200, {"ok": True})
        match = re.fullmatch(r"/jobs/(latest|[0-9a-f]{32})", self.path)
        if match:
            job = self.jobs.get(match.group(1))
            return self._send(200, public(job)) if job else self._send(404, {"error": "not found"})
        self._send(404, {"error": "not found"})

    def do_POST(self):
        if not self._authorized():
            return self._send(401, {"error": "unauthorized"})
        if self.path == "/new":
            write_private(STATE_FILE, json.dumps({}))
            return self._send(200, {"ok": True})
        if self.path != "/ask":
            return self._send(404, {"error": "not found"})
        body = self._body()
        if body is None or not isinstance(body.get("text"), str):
            return self._send(400, {"error": "bad request"})
        text = CONTROL.sub("", body["text"]).strip()
        if not text or len(text) > MAX_TEXT:
            return self._send(400, {"error": "bad request"})
        wait = body.get("wait", 25)
        wait = max(0, min(int(wait) if isinstance(wait, (int, float)) else 25, MAX_WAIT))
        job = self.jobs.start(text, bool(body.get("new")))
        if job is None:
            return self._send(409, {"error": "busy"})
        job["event"].wait(wait)
        self._send(200, public(job))


def main() -> None:
    config = load_json(CONFIG_FILE, {})
    if not config.get("claude"):
        sys.exit("config.json has no path to claude; run install.sh again")
    try:
        os.chmod(TOKEN_FILE, 0o600)
        token = TOKEN_FILE.read_text("utf-8").strip().encode("utf-8")
    except OSError:
        sys.exit("no token; run install.sh again")
    if len(token) < 32:
        sys.exit("token too short; run install.sh again")
    Handler.token = token
    Handler.jobs = Jobs(config)
    port = int(config.get("port", 8790))
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    log_error(f"Murmur Bridge listening on 127.0.0.1:{port}")
    server.serve_forever()


if __name__ == "__main__":
    main()
