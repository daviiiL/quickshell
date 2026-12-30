import base64
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from urllib.parse import unquote, urlsplit

LIMIT = 20_000_000


class SaveFailed(ValueError):
    pass


def local(uri):
    url = urlsplit(uri)
    if url.scheme != "file" or url.netloc not in ("", "localhost") or url.query or url.fragment:
        raise ValueError("Only local files can be attached")
    path = Path(unquote(url.path, errors="strict"))
    if not path.is_absolute() or not path.is_file():
        raise ValueError("Choose a local file that still exists")
    if path.stat().st_size > LIMIT:
        raise ValueError("Attachments must be 20 MB or smaller")
    return {"uri": path.as_uri(), "name": path.name}


def read_clipboard(mime):
    with subprocess.Popen(["wl-paste", "--no-newline", "--type", mime], stdout=subprocess.PIPE) as proc:
        data = proc.stdout.read(LIMIT + 1)
        if len(data) > LIMIT:
            proc.kill()
            raise ValueError("Attachments must be 20 MB or smaller")
        if proc.wait() or not data:
            raise ValueError("Could not read the clipboard")
        return data


def store():
    try:
        folder = Path(os.environ["XDG_RUNTIME_DIR"]) / "opencode-panel"
        folder.mkdir(mode=0o700, exist_ok=True)
    except (KeyError, OSError):
        raise ValueError("Could not save the screenshot") from None
    return folder


def save(data, extension):
    owned = None
    try:
        folder = store()
        for old in folder.glob("screenshot-*"):
            if old.stat().st_mtime < time.time() - 7 * 86400:
                old.unlink()
        stamp = time.strftime("%Y%m%d-%H%M%S")
        for n in range(1, 1000):
            path = folder / f"screenshot-{stamp}-{n}.{extension}"
            try:
                descriptor = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            except FileExistsError:
                continue
            owned = path
            with os.fdopen(descriptor, "wb") as file:
                file.write(data)
            return {"uri": path.as_uri(), "name": path.name, "owned": True}
    except (OSError, ValueError):
        pass
    if owned:
        try:
            owned.unlink(missing_ok=True)
        except OSError:
            pass
    raise SaveFailed("Could not save the screenshot")


def discard(paths):
    folder = store()
    for path in map(Path, paths):
        if path.parent == folder and path.name.startswith("screenshot-") and not path.is_symlink():
            path.unlink(missing_ok=True)
    return {}


def collect(urls, keep=False):
    if not urls:
        types = subprocess.check_output(["wl-paste", "--list-types"], text=True).splitlines()
        if "text/uri-list" in types:
            urls = [u for u in read_clipboard("text/uri-list").decode().splitlines() if u and not u.startswith("#")]
            if not urls or not all(u.startswith("file:") for u in urls):
                return {"paste": True}
        else:
            for mime in ("image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp", "image/avif"):
                if mime in types:
                    if keep:
                        return {"files": [save(read_clipboard(mime), mime.split("/")[1])]}
                    data = base64.b64encode(read_clipboard(mime)).decode("ascii")
                    return {"files": [{"uri": f"data:{mime};base64,{data}", "name": "clipboard." + mime.split("/")[1]}]}
            return {"paste": True}
    return {"files": [local(u) for u in urls]}


if __name__ == "__main__":
    try:
        if sys.argv[1:2] == ["--discard"]:
            result = discard(sys.argv[2:])
        elif sys.argv[1:2] == ["--save"]:
            result = collect(sys.argv[2:], True)
        else:
            result = collect(sys.argv[1:])
    except (OSError, subprocess.SubprocessError, UnicodeError):
        result = {"error": "Could not read the attachment"}
    except SaveFailed as exc:
        result = {"error": str(exc), "saveFailed": True}
    except ValueError as exc:
        result = {"error": str(exc)}
    print(json.dumps(result))
