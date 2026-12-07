#!/usr/bin/env python3
"""Live auto-updater that watches project files and redeploys to connected physical Android devices."""

from __future__ import annotations

import argparse
import hashlib
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parent.parent
WATCH_DIRS = ("scripts", "scenes", "levels", "data", "assets", "resources")
WATCH_FILES = ("project.godot", "export_presets.cfg")
WATCH_EXTS = {
    ".gd",
    ".tscn",
    ".tres",
    ".res",
    ".gdshader",
    ".shader",
    ".cfg",
    ".godot",
    ".png",
    ".jpg",
    ".jpeg",
    ".webp",
    ".svg",
    ".glb",
    ".gltf",
    ".ogg",
    ".wav",
    ".mp3",
    ".ttf",
    ".otf",
    ".json",
}
IGNORE_PARTS = {".git", ".godot", "build", "scratch", "tests", ".agents", "__pycache__", "godot_ai"}
IGNORE_FILENAMES = {"deploy_android.sh", ".DS_Store"}

PID_FILE = Path("/tmp/busparty_android_watch.pid")
LOG_FILE = Path("/tmp/busparty_android_watch.log")
STATE_FILE = Path("/tmp/busparty_android_deployed.sha256")
DEPLOY_SCRIPT = PROJECT_DIR / "scripts" / "deploy_android.sh"


def _should_ignore(path: Path) -> bool:
    name = path.name
    if name in IGNORE_FILENAMES or name.endswith((".uid", ".import", ".tmp")):
        return True
    if any(part in IGNORE_PARTS or part.startswith(".godot_backup") for part in path.parts):
        return True
    return False


def _iter_watched_files() -> list[Path]:
    files: list[Path] = []
    for rel_file in WATCH_FILES:
        p = PROJECT_DIR / rel_file
        if p.is_file():
            files.append(p)
    for rel_dir in WATCH_DIRS:
        base = PROJECT_DIR / rel_dir
        if not base.is_dir():
            continue
        for root, dirnames, filenames in os.walk(base):
            dirnames[:] = [d for d in sorted(dirnames) if d not in IGNORE_PARTS and not d.startswith(".")]
            root_path = Path(root)
            for fname in sorted(filenames):
                fpath = root_path / fname
                if _should_ignore(fpath):
                    continue
                if fpath.suffix.lower() in WATCH_EXTS:
                    files.append(fpath)
    return sorted(set(files))


def compute_project_hash() -> str:
    h = hashlib.sha256()
    for fpath in _iter_watched_files():
        rel = fpath.relative_to(PROJECT_DIR).as_posix()
        h.update(rel.encode("utf-8"))
        h.update(b"\0")
        try:
            raw = fpath.read_bytes()
        except OSError:
            continue
        if rel == "project.godot":
            # Godot's MCP export plugin strips/restores _mcp_game_helper temporarily during export.
            filtered = b"\n".join(
                line for line in raw.splitlines() if b"_mcp_game_helper" not in line
            )
            h.update(filtered)
        else:
            h.update(raw)
        h.update(b"\n")
    return h.hexdigest()


def _is_pid_running(pid: int) -> bool:
    if pid <= 0:
        return False
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def _read_running_pid() -> int:
    if not PID_FILE.is_file():
        return -1
    try:
        pid = int(PID_FILE.read_text(encoding="utf-8").strip())
    except (ValueError, OSError):
        return -1
    return pid if _is_pid_running(pid) else -1


def _has_connected_device() -> bool:
    adb = os.environ.get("ADB_BIN") or os.path.expanduser("~/Library/Android/sdk/platform-tools/adb")
    if not os.path.exists(adb):
        adb = "adb"
    try:
        res = subprocess.run([adb, "devices"], capture_output=True, text=True, timeout=5, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return False
    for line in res.stdout.splitlines()[1:]:
        parts = line.split()
        if len(parts) >= 2 and parts[1] == "device" and not parts[0].startswith("emulator-"):
            return True
    return False


def _log(msg: str) -> None:
    line = f"[{time.strftime('%H:%M:%S')}] {msg}"
    print(line, flush=True)


def run_watch(poll_interval: float, debounce_seconds: float, sync_on_start: bool) -> int:
    existing = _read_running_pid()
    if existing > 0 and existing != os.getpid():
        _log(f"Watcher already running (PID {existing}).")
        return 0

    PID_FILE.write_text(str(os.getpid()), encoding="utf-8")

    def _cleanup(_signum=None, _frame=None) -> None:
        if PID_FILE.is_file() and PID_FILE.read_text(encoding="utf-8").strip() == str(os.getpid()):
            PID_FILE.unlink(missing_ok=True)
        sys.exit(0)

    signal.signal(signal.SIGTERM, _cleanup)
    signal.signal(signal.SIGINT, _cleanup)

    last_deployed = STATE_FILE.read_text(encoding="utf-8").strip() if STATE_FILE.is_file() else ""
    baseline = compute_project_hash()
    if not last_deployed:
        STATE_FILE.write_text(baseline, encoding="utf-8")
        last_deployed = baseline

    _log(f"Watching project for physical Android auto-update (PID {os.getpid()}, hash {baseline[:12]})...")
    pending_hash: str | None = baseline if (sync_on_start and baseline != last_deployed) else None
    last_change_ts = time.monotonic()

    try:
        while True:
            time.sleep(poll_interval)
            current = compute_project_hash()
            if current != baseline:
                baseline = current
                pending_hash = current
                last_change_ts = time.monotonic()
                _log(f"Change detected ({current[:12]}), waiting {debounce_seconds:.1f}s debounce...")
                continue

            if pending_hash is not None and (time.monotonic() - last_change_ts) >= debounce_seconds:
                if not _has_connected_device():
                    _log("No physical Android device connected yet; waiting until device connects...")
                    last_change_ts = time.monotonic()
                    continue
                _log(f"Triggering auto-deploy for {pending_hash[:12]}...")
                res = subprocess.run(["/bin/zsh", str(DEPLOY_SCRIPT)], cwd=str(PROJECT_DIR), check=False)
                if res.returncode == 0:
                    baseline = compute_project_hash()
                    STATE_FILE.write_text(baseline, encoding="utf-8")
                    pending_hash = None
                else:
                    _log(f"Deploy exited with code {res.returncode}; will retry on next change.")
                    pending_hash = None
    finally:
        _cleanup()


def _run_stop_hook() -> int:
    try:
        import json
        payload = json.load(sys.stdin)
    except Exception:
        payload = {}
    if not isinstance(payload, dict) or not payload.get("continuationActive", False):
        if _has_connected_device():
            subprocess.run(
                ["/bin/zsh", str(DEPLOY_SCRIPT), "--if-changed"],
                cwd=str(PROJECT_DIR),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                check=False,
            )
    print("{}", flush=True)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Watch Godot project and auto-update connected Android device.")
    parser.add_argument("--hash-only", action="store_true", help="Print normalized project content hash and exit.")
    parser.add_argument("--status", action="store_true", help="Report watcher status.")
    parser.add_argument("--stop", action="store_true", help="Stop running watcher daemon.")
    parser.add_argument("--ensure-daemon", action="store_true", help="Start detached background watcher if not running.")
    parser.add_argument("--stop-hook", action="store_true", help="Antigravity Stop hook handler.")
    parser.add_argument("--poll", type=float, default=0.75, help="Poll interval seconds.")
    parser.add_argument("--debounce", type=float, default=1.5, help="Debounce window seconds.")
    parser.add_argument("--sync-on-start", action="store_true", help="Deploy immediately if workspace differs from stamp.")
    args = parser.parse_args()

    if args.stop_hook:
        return _run_stop_hook()
    if args.hash_only:
        print(compute_project_hash())
        return 0
    if args.status:
        pid = _read_running_pid()
        print(f"RUNNING pid={pid}" if pid > 0 else "STOPPED")
        return 0 if pid > 0 else 1
    if args.stop:
        pid = _read_running_pid()
        if pid > 0:
            os.kill(pid, signal.SIGTERM)
            print(f"Stopped watcher pid={pid}")
        else:
            print("Watcher not running")
        return 0
    if args.ensure_daemon:
        pid = _read_running_pid()
        if pid > 0:
            return 0
        with open(LOG_FILE, "a", encoding="utf-8") as log_f, open(os.devnull, "rb") as devnull:
            subprocess.Popen(
                [sys.executable, str(Path(__file__).resolve()), "--poll", str(args.poll), "--debounce", str(args.debounce)],
                cwd=str(PROJECT_DIR),
                stdin=devnull,
                stdout=log_f,
                stderr=log_f,
                start_new_session=True,
                close_fds=True,
            )
        return 0

    return run_watch(args.poll, args.debounce, args.sync_on_start)


if __name__ == "__main__":
    raise SystemExit(main())
