#!/usr/bin/env python3
import json
import os
import selectors
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time


def which(name):
    return shutil.which(name) or ""


def private_dir(path):
    try:
        info = os.lstat(path)
    except FileNotFoundError:
        try:
            os.makedirs(path, mode=0o700, exist_ok=True)
            os.chmod(path, 0o700)
            return True
        except OSError:
            return False
    except OSError:
        return False
    if stat.S_ISLNK(info.st_mode) or not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid():
        return False
    try:
        if stat.S_IMODE(info.st_mode) & 0o077:
            os.chmod(path, 0o700)
    except OSError:
        return False
    return True


def valid_entry_id(entry_id):
    return bool(re.fullmatch(r"[A-Za-z0-9._-]+", entry_id or "")) and ".." not in entry_id


def probe(state_dir, cache_dir, paste_script):
    os.makedirs(state_dir, exist_ok=True)
    os.makedirs(cache_dir, mode=0o700, exist_ok=True)
    cutoff = time.time() - 3 * 86400
    for name in os.listdir(cache_dir):
        path = os.path.join(cache_dir, name)
        try:
            if os.path.isfile(path) and os.path.getmtime(path) < cutoff:
                os.unlink(path)
        except OSError:
            pass
    tools = {}
    for key, binary in (
        ("cliphist", "cliphist"),
        ("wlCopy", "wl-copy"),
        ("wlPaste", "wl-paste"),
        ("setpriv", "setpriv"),
    ):
        tools[key] = bool(which(binary))
    external = 0
    try:
        uid = os.getuid()
        pattern = re.compile(r"^(?:setpriv\s+.*)?(?:\S*/)?wl-paste\s+.*--watch.*clipboard-store\.sh")
        for entry in os.listdir("/proc"):
            if not entry.isdigit():
                continue
            try:
                stat = os.stat("/proc/" + entry)
                if stat.st_uid != uid:
                    continue
                raw = open("/proc/" + entry + "/cmdline", "rb").read()
                args = " ".join(part.decode("utf-8", "replace") for part in raw.split(b"\0") if part)
                if pattern.match(args):
                    external = 1
                    break
            except OSError:
                continue
    except OSError:
        pass
    lines = []
    for key, value in tools.items():
        lines.append(f"{key}={1 if value else 0}")
    lines.append(f"extWatcher={external}")
    paste_json = ""
    try:
        result = subprocess.run([sys.executable, paste_script, "--probe"], capture_output=True, text=True, timeout=5)
        if result.returncode == 0:
            paste_json = result.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        pass
    lines.append("pasteJson=" + paste_json)
    print("\n".join(lines))
    return 0


def backup_delete(undo_dir, entry_id, out_path):
    if not private_dir(undo_dir):
        return 1
    if os.path.abspath(out_path) != os.path.join(os.path.abspath(undo_dir), "last.bin"):
        return 1
    if not valid_entry_id(entry_id) or entry_id.startswith("-"):
        return 1
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    try:
        result = subprocess.run([cliphist, "decode", entry_id], capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return 1
    if result.returncode != 0:
        return 1
    if not result.stdout:
        return 1
    temp_path = None
    try:
        fd, temp_path = tempfile.mkstemp(prefix=".undo-", dir=undo_dir)
        with os.fdopen(fd, "wb") as handle:
            handle.write(result.stdout)
        os.replace(temp_path, out_path)
    except OSError:
        if temp_path:
            try:
                os.unlink(temp_path)
            except OSError:
                pass
        return 1
    return 0


def undo_delete(undo_dir, max_items, file_path):
    if not private_dir(undo_dir):
        return 1
    if os.path.dirname(os.path.abspath(file_path)) != os.path.abspath(undo_dir) or os.path.basename(file_path) != "last.bin":
        return 1
    try:
        max_items = int(max_items)
    except (TypeError, ValueError):
        return 1
    if max_items < 50 or max_items > 750 or max_items % 50 != 0:
        return 1
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    try:
        fd = os.open(file_path, os.O_RDONLY | os.O_NOFOLLOW)
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            os.close(fd)
            return 1
        with os.fdopen(fd, "rb") as handle:
            data = handle.read()
    except OSError as error:
        print("unable to read clipboard undo file: " + str(error), file=sys.stderr)
        return 1
    if not data:
        try:
            os.unlink(file_path)
        except OSError:
            pass
        return 1
    try:
        result = subprocess.run([cliphist, "-max-items", str(max_items), "store"], input=data, capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return 1
    if result.returncode != 0:
        if result.stderr:
            print(result.stderr.decode("utf-8", "replace").strip(), file=sys.stderr)
        return 1
    try:
        os.unlink(file_path)
    except OSError:
        pass
    return 0


def expire_undo(undo_dir, cutoff_ms):
    """Only unlink our own last.bin, and never a newer delete's backup."""
    try:
        cutoff_ns = int(cutoff_ms) * 1_000_000 + 999_999
        directory = os.open(undo_dir, os.O_DIRECTORY | os.O_NOFOLLOW)
    except FileNotFoundError:
        return 0
    except (ValueError, TypeError, OSError):
        return 1
    try:
        folder = os.fstat(directory)
        if folder.st_uid != os.getuid() or stat.S_IMODE(folder.st_mode) & 0o077:
            return 1
        target = os.stat("last.bin", dir_fd=directory, follow_symlinks=False)
        if not stat.S_ISREG(target.st_mode) or target.st_uid != os.getuid():
            return 1
        if target.st_mtime_ns <= cutoff_ns:
            os.unlink("last.bin", dir_fd=directory)
    except FileNotFoundError:
        pass
    except OSError:
        return 1
    finally:
        os.close(directory)
    return 0


def clear_cache(cache_dir, undo_dir=None):
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    try:
        result = subprocess.run([cliphist, "wipe"], capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return 1
    if result.returncode != 0:
        return 1
    try:
        for name in os.listdir(cache_dir):
            path = os.path.join(cache_dir, name)
            try:
                if os.path.isdir(path) and not os.path.islink(path):
                    shutil.rmtree(path)
                else:
                    os.unlink(path)
            except OSError:
                pass
    except OSError:
        pass
    return expire_undo(undo_dir, time.time_ns() // 1_000_000) if undo_dir else 0


def inspect_image(cache_dir, entry_id, cache_path):
    cliphist = which("cliphist")
    if not cliphist:
        return 127
    if not valid_entry_id(entry_id):
        return 1
    os.makedirs(cache_dir, mode=0o700, exist_ok=True)
    cache_root = os.path.realpath(cache_dir)
    target = os.path.realpath(cache_path)
    basename = os.path.basename(target)
    prefix = entry_id + "."
    if os.path.dirname(target) != cache_root or not basename.startswith(prefix):
        return 1
    if not re.fullmatch(r"[A-Za-z0-9]+", basename[len(prefix):]):
        return 1
    try:
        if os.path.getsize(cache_path) > 0:
            return 0
    except OSError:
        pass
    try:
        fd, temp_path = tempfile.mkstemp(prefix=entry_id + ".", suffix=".tmp", dir=cache_dir)
    except OSError:
        return 1
    try:
        with os.fdopen(fd, "wb") as handle:
            result = subprocess.run([cliphist, "decode", entry_id], stdout=handle, stderr=subprocess.DEVNULL, timeout=5)
        if result.returncode != 0 or os.path.getsize(temp_path) <= 0:
            try:
                os.unlink(temp_path)
            except OSError:
                pass
            return 1
        os.replace(temp_path, target)
    except (OSError, subprocess.SubprocessError):
        try:
            os.unlink(temp_path)
        except OSError:
            pass
        return 1
    return 0



MAX_JOIN_COUNT = 32
MAX_JOIN_BYTES = 1024 * 1024
MAX_ENTRY_BYTES = 256 * 1024


def read_entry(cliphist, entry_id, deadline):
    """Read a single cliphist pipe with both a time and a byte limit."""
    if time.monotonic() >= deadline:
        raise TimeoutError
    with subprocess.Popen(
        [cliphist, "decode", entry_id],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    ) as process:
        try:
            data = bytearray()
            with selectors.DefaultSelector() as selector:
                selector.register(process.stdout, selectors.EVENT_READ)
                while True:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0 or not selector.select(remaining):
                        raise TimeoutError
                    chunk = os.read(process.stdout.fileno(), 65536)
                    if not chunk:
                        break
                    if len(data) + len(chunk) > MAX_ENTRY_BYTES:
                        raise OverflowError
                    data.extend(chunk)
            if process.wait(timeout=max(0, deadline - time.monotonic())):
                raise OSError
            return data.decode("utf-8")
        finally:
            if process.poll() is None:
                process.kill()


def join_text(raw):
    """Validate the complete request before returning any text. Never publish here."""
    request = json.loads(raw.decode("utf-8"))
    if not isinstance(request, dict) or set(request) != {"items", "separator"}:
        raise ValueError
    items, separator = request["items"], request["separator"]
    if separator not in ("\n", " ", ", ") or not isinstance(items, list) or not 1 <= len(items) <= MAX_JOIN_COUNT:
        raise ValueError
    ids = set()
    for item in items:
        if not isinstance(item, dict) or len(item) != 1:
            raise ValueError
        entry = item.get("id")
        if "id" in item:
            if not isinstance(entry, str) or not re.fullmatch(r"[0-9]{1,20}", entry) or entry in ids:
                raise ValueError
            ids.add(entry)
        elif not isinstance(item.get("text"), str) or len(item["text"]) > 8000:
            raise ValueError

    deadline = time.monotonic() + 5
    cliphist = which("cliphist") if ids else ""
    if ids and not cliphist:
        raise OSError
    parts = []
    size = len(separator) * (len(items) - 1)
    for item in items:
        text = read_entry(cliphist, item["id"], deadline) if "id" in item else item["text"]
        if not text or re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]", text):
            raise UnicodeError
        size += len(text.encode("utf-8"))
        if size > MAX_JOIN_BYTES:
            raise OverflowError
        parts.append(text)
    return separator.join(parts)


def prepare_join():
    # A pin can take up to 6 bytes per UTF-16 unit in JSON. No payload,
    # preview, decoded text or external stderr belongs in diagnostics.
    request_limit = 2 * MAX_JOIN_BYTES
    try:
        raw = sys.stdin.buffer.read(request_limit + 1)
        if len(raw) > request_limit:
            return 3
        output = join_text(raw)
        sys.stdout.buffer.write(json.dumps(output, ensure_ascii=False).encode("utf-8"))
    except (TimeoutError, subprocess.TimeoutExpired):
        return 6
    except OverflowError:
        return 3
    except OSError:
        return 4
    except UnicodeError:
        return 5
    except (ValueError, RecursionError):
        return 2
    return 0


def main(argv):
    if len(argv) < 2:
        return 2
    command = argv[1]
    if command == "prepare-join" and len(argv) == 2:
        return prepare_join()
    if command == "probe" and len(argv) >= 5:
        return probe(argv[2], argv[3], argv[4])
    if command == "backup-delete" and len(argv) >= 5:
        return backup_delete(argv[2], argv[3], argv[4])
    if command == "undo-delete" and len(argv) >= 5:
        return undo_delete(argv[2], argv[3], argv[4])
    if command == "expire-undo" and len(argv) == 4:
        return expire_undo(argv[2], argv[3])
    if command == "clear" and len(argv) in (3, 4):
        return clear_cache(argv[2], argv[3] if len(argv) == 4 else None)
    if command == "inspect-image" and len(argv) >= 5:
        return inspect_image(argv[2], argv[3], argv[4])
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
