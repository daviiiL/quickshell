from contextlib import contextmanager, suppress
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import random
import shutil
import socket
import sys
import threading
import time
import uuid


STALE = 60
TIMEOUT = 5 * 60


def expired(*paths):
    for path in paths:
        try:
            return time.time() - path.stat().st_mtime > STALE
        except (FileNotFoundError, NotADirectoryError):
            continue
    return False


def stale(directory):
    return expired(directory / "heartbeat", directory / "meta.json", directory)


def remove(directory):
    with suppress(FileNotFoundError, NotADirectoryError):
        shutil.rmtree(directory)


def acquire(directory):
    try:
        directory.mkdir(mode=0o700)
        return True
    except FileExistsError:
        if not stale(directory):
            return False
    breaker = directory.with_suffix(".lock.breaker")
    try:
        breaker.mkdir(mode=0o700)
    except FileExistsError:
        if expired(breaker):
            with suppress(OSError):
                remove(breaker)
        return False
    except (FileNotFoundError, NotADirectoryError):
        return False
    try:
        if not stale(directory):
            return False
        remove(directory)
        try:
            directory.mkdir(mode=0o700)
            return True
        except FileExistsError:
            return False
    finally:
        with suppress(OSError):
            remove(breaker)


@contextmanager
def locked(path, timeout=TIMEOUT):
    key = hashlib.sha1(str(path).encode()).hexdigest()
    directory = path.parent.parent / "locks" / (key + ".lock")
    directory.parent.mkdir(parents=True, exist_ok=True)
    deadline = time.monotonic() + timeout
    delay = 100
    while not acquire(directory):
        if time.monotonic() > deadline:
            raise TimeoutError(f"Timed out waiting for lock: {path}")
        spread = delay * 3 // 10
        time.sleep((delay + random.randint(-spread, spread)) / 1000)
        delay = min(2000, delay * 17 // 10)

    meta = directory / "meta.json"
    heartbeat = directory / "heartbeat"

    def check():
        owner = json.loads(meta.read_text())
        if not isinstance(owner, dict) or owner.get("token") != token:
            raise ValueError("OpenCode tabs lock ownership lost")

    def refresh():
        while not stop.wait(max(0.1, STALE / 3)):
            with suppress(OSError):
                os.utime(heartbeat.name, dir_fd=lock_fd)

    lock_fd = os.open(directory, os.O_RDONLY | os.O_DIRECTORY)
    created = []

    def create(name, flags):
        fd = os.open(name, flags, 0o600, dir_fd=lock_fd)
        created.append(name)
        return fd

    def cleanup():
        for name in reversed(created):
            with suppress(FileNotFoundError):
                os.unlink(name, dir_fd=lock_fd)
        with suppress(FileNotFoundError):
            if os.path.samestat(os.fstat(lock_fd), directory.stat()):
                directory.rmdir()

    try:
        token = str(uuid.uuid4())
        open(heartbeat.name, "x", opener=create).close()
        with open(meta.name, "x", opener=create) as out:
            json.dump(dict(token=token, pid=os.getpid(), hostname=socket.gethostname(),
                           createdAt=datetime.now(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")),
                      out, indent=2)
        if not os.path.samestat(os.fstat(lock_fd), directory.stat()):
            raise ValueError("OpenCode tabs lock ownership lost")
        stop = threading.Event()
        thread = threading.Thread(target=refresh)
        thread.start()
    except BaseException:
        with suppress(OSError):
            cleanup()
        raise
    else:
        try:
            yield lock_fd, check
        finally:
            stop.set()
            thread.join()
            check()
            cleanup()
    finally:
        os.close(lock_fd)


def empty():
    return {"tabs": []}


def text(value):
    return isinstance(value, str) and value.strip() and "\0" not in value


def valid_tab(tab):
    return (isinstance(tab, dict) and text(tab.get("sessionID"))
            and (tab.get("title") is None or isinstance(tab["title"], str)))


def load(path):
    if path.is_symlink():
        raise ValueError("Refusing to replace a tabs symlink")
    try:
        state = json.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError:
        return {"global": empty(), "cwd": {}}
    if not isinstance(state, dict) or not isinstance(state.get("cwd"), dict):
        raise ValueError("Invalid OpenCode tabs file")
    for bucket in [state.get("global", empty()), *state["cwd"].values()]:
        if (not isinstance(bucket, dict) or not isinstance(bucket.get("tabs"), list)
                or not all(map(valid_tab, bucket["tabs"]))):
            raise ValueError("Invalid OpenCode tab bucket")
    return state


def apply(scopes, change):
    op = change["op"]
    cwd = change["cwd"]
    sid = change["sessionID"]
    if cwd not in scopes:
        if op != "open":
            return False
        scopes[cwd] = empty()
    tabs = scopes[cwd]["tabs"]
    if op == "close":
        kept = [tab for tab in tabs if tab["sessionID"] != sid]
        scopes[cwd]["tabs"] = kept
        return len(kept) != len(tabs)
    for tab in tabs:
        if tab["sessionID"] == sid:
            if op == "rename" and tab.get("title") != change["title"]:
                tab["title"] = change["title"]
                return True
            return False
    if op == "open":
        tab = {"sessionID": sid}
        if "title" in change:
            tab["title"] = change["title"]
        tabs.append(tab)
        return True
    return False


def write_atomic(path, state, lock_fd, check):
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        mode = path.stat().st_mode & 0o777
    except FileNotFoundError:
        mode = 0o644
    temp = f"{path.name}.{os.getpid()}.{uuid.uuid4()}.tmp"
    fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=lock_fd)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as out:
            json.dump(state, out, allow_nan=False, ensure_ascii=False, separators=(",", ":"))
            out.flush()
            os.fchmod(out.fileno(), mode)
            os.fsync(out.fileno())
        check()
        os.replace(temp, path, src_dir_fd=lock_fd)
    except BaseException:
        with suppress(OSError):
            os.unlink(temp, dir_fd=lock_fd)
        raise
    with suppress(OSError):
        directory = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)


def update(path, changes, timeout=TIMEOUT):
    if not path.is_absolute() or not isinstance(changes, list) or not changes:
        raise ValueError("Expected absolute tabs path and ordered mutations")
    for change in changes:
        if (not valid_tab(change) or change.get("op") not in ("open", "close", "rename")
                or not text(change.get("cwd")) or not change["cwd"].startswith("/")
                or change["op"] == "rename" and not text(change.get("title"))):
            raise ValueError("Invalid tab mutation")
    with locked(path, timeout) as (lock_fd, check):
        state = load(path)
        dirty = False
        for change in changes:
            dirty |= apply(state["cwd"], change)
        if dirty:
            write_atomic(path, state, lock_fd, check)


if __name__ == "__main__":
    os.umask(0o077)
    try:
        update(Path(sys.argv[1]), json.load(sys.stdin))
    except (OSError, ValueError, IndexError) as error:
        sys.exit(str(error))
