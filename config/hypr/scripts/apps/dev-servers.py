#!/usr/bin/env python3
"""The development servers you have listening, as JSON: the tools card's
Servers page (config/quickshell/tools/ServersPage.qml).

  dev-servers.py list            every TCP port listening that belongs to a
                                 process of yours started inside a project
                                 under $HOME, and the ones seen before that
                                 aren't any more ("history")
  dev-servers.py stop PID PORT   end the server on PORT, as Ctrl+C would
  dev-servers.py restart KEY     start a server from the history again: the
                                 same command in the same folder (its output
                                 in ~/.local/state/auch/dev-servers/KEY.log),
                                 or its systemd unit restarted, or adb's
                                 server started again
  dev-servers.py forget KEY      take it out of the history

A project is a folder with a marker (package.json, Cargo.toml, .git...), found
by walking up from the process's folder; listeners outside one are left out.
Sockets come from `ss`, which names the owner only for your own processes.

From impasto's scripts/servers.py (andreumassanet/impasto, GPL-3.0, by Andreu
Massanet), as it is but for this note and --status. `network` in a row: it
listens beyond localhost (0.0.0.0, ::, an address).

History: ~/.local/state/auch/dev-servers.json, the 30 latest servers by folder
and command, with last port and time seen. Only the command line is kept, never
the environment (it can hold keys): a restart uses the shell's own.
"""

import hashlib
import json
import os
import shutil
import signal
import subprocess
import sys
import time

HOME = os.path.realpath(os.path.expanduser("~"))
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local", "state"), "auch")
HISTORY = os.path.join(STATE, "dev-servers.json")
LOGS = os.path.join(STATE, "dev-servers")
KEEP = 30

MARKERS = (
    "package.json", "deno.json", "deno.jsonc", "Cargo.toml", "go.mod",
    "pyproject.toml", "requirements.txt", "manage.py", "Gemfile",
    "composer.json", "mix.exs", "pom.xml", "build.gradle", "build.gradle.kts",
    ".git",
)

# Executables whose first argument is the program actually running.
INTERPRETERS = ("node", "nodejs", "bun", "deno", "python", "ruby", "php")

KINDS = {
    "node": "node", "nodejs": "node", "bun": "node", "deno": "deno",
    "python": "python", "ruby": "ruby", "php": "php", "java": "java",
}

MARKER_KINDS = {
    "Cargo.toml": "rust", "go.mod": "go", "package.json": "node",
    "pyproject.toml": "python", "manage.py": "python",
    "requirements.txt": "python", "Gemfile": "ruby", "composer.json": "php",
    "pom.xml": "java", "build.gradle": "java", "build.gradle.kts": "java",
}


def sockets():
    """(pid, port, host) for every listening TCP socket ss can name."""
    try:
        result = subprocess.run(
            ["ss", "-Hltnp"], capture_output=True, text=True, timeout=5, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    found = []
    for line in result.stdout.splitlines():
        fields = line.split()
        if len(fields) < 6 or "pid=" not in line:
            continue
        host, _, port = fields[3].rpartition(":")
        if not port.isdigit():
            continue
        host = host.strip("[]").split("%")[0]
        pids = sorted({int(part.split(",")[0]) for part in line.split("pid=")[1:]})
        found.append((pids[0], int(port), host))
    return found


def loopback(host):
    return host.startswith(("127.", "::ffff:127.")) or host in ("::1", "localhost")


def project(cwd):
    """The nearest directory at or above cwd, inside $HOME, with a marker."""
    path = cwd
    while path.startswith(HOME + os.sep):
        for marker in MARKERS:
            if os.path.exists(os.path.join(path, marker)):
                return path, marker
        path = os.path.dirname(path)
    return None, None


def plain(word):
    """A subcommand rather than a flag, a path or a value."""
    return word.isalpha() and word.islower()


def tool(script):
    """What a script path names: the package under node_modules, or the file."""
    parts = os.path.normpath(script).split("/")
    if "node_modules" in parts:
        index = len(parts) - 1 - parts[::-1].index("node_modules")
        rest = parts[index + 1:]
        if rest and rest[0] == ".bin" and len(rest) > 1:
            return rest[1]
        if rest and rest[0].startswith("@") and len(rest) > 1:
            return f"{rest[0]}/{rest[1]}"
        if rest:
            return rest[0]
    return os.path.basename(script)


def runner(name, args):
    """How the server reads to a person: `vite`, `astro dev`, `http.server`."""
    if name.startswith(INTERPRETERS):
        for index, arg in enumerate(args):
            if arg == "-m" and index + 1 < len(args):
                rest = args[index + 2:]
                return args[index + 1] + (f" {rest[0]}" if rest and plain(rest[0]) else "")
            if arg in ("run", "serve", "task") and name.startswith("deno"):
                continue
            if not arg.startswith("-"):
                rest = args[index + 1:]
                return tool(arg) + (f" {rest[0]}" if rest and plain(rest[0]) else "")
        return name
    return name + (f" {args[0]}" if args and plain(args[0]) else "")


def boot_time():
    try:
        with open("/proc/stat", encoding="ascii") as handle:
            for line in handle:
                if line.startswith("btime "):
                    return int(line.split()[1])
    except OSError:
        pass
    return 0


def started(pid, btime):
    """When the process started, in seconds since the epoch."""
    try:
        with open(f"/proc/{pid}/stat", encoding="ascii", errors="replace") as handle:
            fields = handle.read().rpartition(")")[2].split()
        return btime + int(fields[19]) // os.sysconf("SC_CLK_TCK")
    except (OSError, ValueError, IndexError):
        return 0


def unit(pid):
    """The systemd user service a process runs under ("algo-dashboard.service"),
    or "" (a terminal's, an app's: a scope)."""
    try:
        with open(f"/proc/{pid}/cgroup", encoding="ascii", errors="replace") as handle:
            last = handle.read().strip().splitlines()[-1].rpartition("/")[2]
    except (OSError, IndexError):
        return ""
    if last.endswith(".service") and not last.startswith("user@"):
        return last
    return ""


def key(cwd, argv):
    return hashlib.sha1((cwd + "\0" + "\0".join(argv)).encode()).hexdigest()[:12]


def describe(pid, btime):
    """The server behind a pid, or None when it is not a project's."""
    try:
        if os.stat(f"/proc/{pid}").st_uid != os.getuid():
            return None
        cwd = os.path.realpath(os.readlink(f"/proc/{pid}/cwd"))
        with open(f"/proc/{pid}/cmdline", "rb") as handle:
            argv = [part.decode(errors="replace") for part in handle.read().split(b"\0") if part]
        exe = os.readlink(f"/proc/{pid}/exe")
    except OSError:
        return None
    root, marker = project(cwd)
    if root is None or not argv:
        return None
    name = os.path.basename(exe).removesuffix(" (deleted)")
    family = next((kind for prefix, kind in KINDS.items() if name.startswith(prefix)), None)
    return {
        "pid": pid,
        "project": os.path.basename(root),
        "path": "~" + root[len(HOME):],
        "runner": runner(name, argv[1:]),
        "kind": family or MARKER_KINDS.get(marker or "", "other"),
        "started": started(pid, btime),
        "cwd": cwd,
        "argv": argv,
        "unit": unit(pid),
        "key": key(cwd, argv),
    }


def servers():
    listening = sockets()
    if listening is None:
        return None
    btime = boot_time()
    known, rows = {}, {}
    for pid, port, host in listening:
        if pid not in known:
            known[pid] = describe(pid, btime)
        if known[pid] is None:
            continue
        row = rows.setdefault((pid, port), dict(known[pid], port=port, network=False))
        row["network"] = row["network"] or not loopback(host)
    return sorted(rows.values(), key=lambda row: row["port"])


def load_history():
    try:
        with open(HISTORY, encoding="utf-8") as handle:
            data = json.load(handle)
        return data if isinstance(data, list) else []
    except (OSError, ValueError):
        return []


def save_history(rows):
    os.makedirs(STATE, exist_ok=True)
    rows = sorted(rows, key=lambda r: r.get("seen", 0), reverse=True)[:KEEP]
    tmp = HISTORY + ".tmp"
    with open(tmp, "w", encoding="utf-8") as handle:
        json.dump(rows, handle)
    os.chmod(tmp, 0o600)
    os.replace(tmp, HISTORY)


def remember(rows):
    """Note every server listening now; give back the ones that aren't."""
    history = {h.get("key"): h for h in load_history() if isinstance(h, dict) and h.get("key")}
    now = int(time.time())
    live = set()
    for row in rows:
        live.add(row["key"])
        history[row["key"]] = {
            "key": row["key"], "project": row["project"], "path": row["path"],
            "runner": row["runner"], "kind": row["kind"], "port": row["port"],
            "cwd": row["cwd"], "argv": row["argv"], "unit": row["unit"], "seen": now,
        }
    save_history(list(history.values()))
    gone = [h for k, h in history.items() if k not in live]
    return sorted(gone, key=lambda h: h.get("seen", 0), reverse=True)


def restart(k):
    entry = next((h for h in load_history() if h.get("key") == k), None)
    if entry is None:
        return {"error": "not in the history"}
    argv, cwd = entry.get("argv") or [], entry.get("cwd") or ""
    if entry.get("unit"):
        # its own service: systemd starts it (and would fight a second copy)
        result = subprocess.run(["systemctl", "--user", "restart", entry["unit"]],
                                capture_output=True, text=True, timeout=20, check=False)
        return {"started": True, "how": entry["unit"]} if result.returncode == 0 else {"error": result.stderr.strip() or "systemctl failed"}
    if argv and os.path.basename(argv[0]) == "adb":
        # adb's server is started by adb itself, not by its own command line
        result = subprocess.run(["adb", "start-server"], capture_output=True, text=True, timeout=20, check=False)
        return {"started": True, "how": "adb start-server"} if result.returncode == 0 else {"error": result.stderr.strip() or "adb failed"}
    if not argv or not os.path.isdir(cwd):
        return {"error": "its folder is gone"}
    if not (os.path.isabs(argv[0]) and os.access(argv[0], os.X_OK)) and shutil.which(argv[0]) is None:
        return {"error": f"{argv[0]} isn't there any more"}
    if any(row["key"] == k for row in (servers() or [])):
        return {"error": "it's running already"}
    os.makedirs(LOGS, exist_ok=True)
    log = os.path.join(LOGS, k + ".log")
    with open(log, "ab") as out:
        child = subprocess.Popen(argv, cwd=cwd, stdin=subprocess.DEVNULL, stdout=out,
                                 stderr=subprocess.STDOUT, start_new_session=True)
    return {"started": True, "pid": child.pid, "log": log}


def forget(k):
    rows = [h for h in load_history() if h.get("key") != k]
    save_history(rows)
    return {"forgotten": True}


def alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def wait(pid, seconds):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if not alive(pid):
            return True
        time.sleep(0.1)
    return not alive(pid)


def stop(pid, port):
    """Interrupt the server's job as a terminal would, then terminate it."""
    listed = servers() or []
    if not any(row["pid"] == pid and row["port"] == port for row in listed):
        return {"error": f"nothing of yours is listening on {port} any more"}
    try:
        group = os.getpgid(pid)
        # Its own job in a terminal: the whole job, npm and all, as Ctrl+C.
        # Otherwise only the process, never a session leader's group or ours.
        if group != os.getsid(pid) and group != os.getpgid(0):
            os.killpg(group, signal.SIGINT)
        else:
            os.kill(pid, signal.SIGINT)
        if not wait(pid, 3):
            os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        return {"stopped": True}
    except PermissionError as error:
        return {"error": str(error)}
    return {"stopped": wait(pid, 2)}


def main():
    verb = sys.argv[1] if len(sys.argv) > 1 else "list"
    if verb == "list":
        rows = servers()
        print(json.dumps({"servers": rows, "history": remember(rows) if rows is not None else load_history()}))
    elif verb == "--status":
        rows = servers() or []
        ports = sorted({row["port"] for row in rows})
        print(json.dumps({
            "text": "\U000F048B",
            "class": "active" if rows else "none",
            "summary": (f"{len(ports)} listening: " + ", ".join(f":{p}" for p in ports[:3])
                        + ("…" if len(ports) > 3 else "")) if rows else "None listening",
        }, ensure_ascii=False))
    elif verb == "stop" and len(sys.argv) == 4 and sys.argv[2].isdigit() and sys.argv[3].isdigit():
        print(json.dumps(stop(int(sys.argv[2]), int(sys.argv[3]))))
    elif verb in ("restart", "forget") and len(sys.argv) == 3 and len(sys.argv[2]) == 12 and all(c in "0123456789abcdef" for c in sys.argv[2]):
        print(json.dumps(restart(sys.argv[2]) if verb == "restart" else forget(sys.argv[2])))
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
