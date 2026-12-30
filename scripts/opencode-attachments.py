import base64
import json
from pathlib import Path
import subprocess
import sys
from urllib.parse import unquote, urlsplit

LIMIT = 20_000_000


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


def collect(urls):
    if not urls:
        types = subprocess.check_output(["wl-paste", "--list-types"], text=True).splitlines()
        if "text/uri-list" in types:
            urls = [u for u in read_clipboard("text/uri-list").decode().splitlines() if u and not u.startswith("#")]
            if not urls or not all(u.startswith("file:") for u in urls):
                return {"paste": True}
        else:
            for mime in ("image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp", "image/avif"):
                if mime in types:
                    data = base64.b64encode(read_clipboard(mime)).decode("ascii")
                    return {"files": [{"uri": f"data:{mime};base64,{data}", "name": "clipboard." + mime.split("/")[1]}]}
            return {"paste": True}
    return {"files": [local(u) for u in urls]}


if __name__ == "__main__":
    try:
        result = collect(sys.argv[1:])
    except (OSError, subprocess.SubprocessError, UnicodeError):
        result = {"error": "Could not read the attachment"}
    except ValueError as exc:
        result = {"error": str(exc)}
    print(json.dumps(result))
