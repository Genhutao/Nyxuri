#!/usr/bin/env python3
"""Review a local Windows program. A separate, explicit request can start Wine."""

from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import shlex
import shutil
import stat
import subprocess
import sys
import unicodedata


def _absolute_path(value: str) -> bool:
    # A path shown in the confirmation must not hide a line break or a bidi
    # override. Wine may also interpret a literal backslash as a separator.
    return (0 < len(value) <= 4096 and os.path.isabs(value)
            and not value.startswith(("//", "\\\\")) and os.path.abspath(value) == value
            and (os.name != "posix" or "\\" not in value)
            and not any(unicodedata.category(c) in {"Cc", "Cf", "Cs", "Zl", "Zp"} for c in value))


def _identity(info: os.stat_result) -> tuple[int, ...]:
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns


_MACHINES = {
    0x014C: "x86", 0x8664: "x64", 0x01C4: "ARM",
    0xAA64: "ARM64", 0xA641: "ARM64EC", 0xA64E: "ARM64X",
}


def _program(path: Path) -> tuple[tuple[int, ...], str] | None:
    """Bounded PE header check, never a claim about the program's safety."""
    if path.suffix.lower() != ".exe" or not stat.S_ISREG(path.lstat().st_mode):
        return None
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_BINARY", 0)
    with os.fdopen(os.open(path, flags), "rb", buffering=0) as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode):
            return None
        header = stream.read(64)
        if len(header) != 64 or header[:2] != b"MZ":
            return None
        offset = int.from_bytes(header[60:64], "little")
        if not 64 <= offset <= info.st_size - 24:
            return None
        stream.seek(offset)
        coff = stream.read(24)
        if len(coff) != 24 or coff[:4] != b"PE\0\0":
            return None
        flags = int.from_bytes(coff[22:24], "little")
        # IMAGE_FILE_EXECUTABLE_IMAGE, excluding renamed DLLs.
        if not flags & 0x0002 or flags & 0x2000:
            return None
        machine = int.from_bytes(coff[4:6], "little")
        return _identity(info), _MACHINES.get(machine, "")


def _wine() -> str:
    # Support a private Wine build without modifying the desktop's PATH.
    # An invalid explicit choice must never silently select another loader.
    override = os.environ.get("NYXURI_WINE_RUNNER")
    if override is not None:
        if _absolute_path(override) and os.path.isfile(override) and os.access(override, os.X_OK):
            return override
        return ""
    # Ignore relative PATH entries such as ".". Preserve absolute wrapper
    # paths instead of resolving a distro's wine symlink to another loader.
    entries = (p.rstrip(os.sep) for p in os.get_exec_path())
    paths = os.pathsep.join(p for p in entries if _absolute_path(p))
    if paths:
        for command in ("wine", "wine64"):
            runner = shutil.which(command, path=paths)
            if runner and _absolute_path(runner) and os.path.isfile(runner):
                return runner
    return ""


def _prefix_arch(registry: Path) -> str:
    # Wine writes #arch before the first key. Read only that header, never
    # scan a large registry or make old prefixes depend on this optional hint.
    flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_BINARY", 0)
    with os.fdopen(os.open(registry, flags), "rb", buffering=0) as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            return ""
        lines = stream.read(1024).splitlines()
    if lines and lines[0] == b"WINE REGISTRY Version 2":
        for line in lines[1:]:
            if line.startswith(b"["):
                break
            if line in (b"#arch=win32", b"#arch=win64"):
                return line[6:].decode("ascii")
    return ""


def inspect_program(filename: str) -> dict[str, str]:
    invalid = {"status": "invalid"}
    if not _absolute_path(filename):
        return invalid
    path = Path(filename)
    try:
        program = _program(path)
    except (OSError, ValueError):
        return invalid
    if not program:
        return invalid
    identity, machine = program

    runner = _wine()
    prefix = os.environ.get("WINEPREFIX", os.path.join(os.path.expanduser("~"), ".wine")).rstrip(os.sep)
    if not _absolute_path(prefix):
        prefix = ""
    override = os.environ.get("NYXURI_WINE_RUNNER")
    plan = {"path": filename, "prefix": prefix, "machine": machine,
            "status": "invalid-runner" if override is not None else "missing-wine"}
    details = [filename, identity, machine, runner, prefix, override, os.environ.get("WINEARCH")]
    if runner:
        plan["status"] = "missing-prefix"
        drive = Path(prefix) / "drive_c"
        registry = Path(prefix) / "system.reg"
        if prefix and drive.is_dir() and registry.is_file() and os.access(registry, os.R_OK):
            arch = _prefix_arch(registry)
            plan["prefixArch"] = arch
            if arch == "win32" and machine in ("x64", "ARM64", "ARM64EC", "ARM64X"):
                plan["status"] = "needs-win64"
            else:
                plan.update(status="ready", runner=runner, command=shlex.join([runner, filename]))
            # Wine may flush system.reg while other programs are running.
            # Track the prefix, C: mapping and architecture, not registry churn.
            details += [arch, _identity(os.stat(runner)), _identity(os.stat(prefix))[:2],
                        _identity(drive.stat())[:2]]
    details.append(plan["status"])
    # Bind both decisions to this exact review. This guards against stale
    # results and file replacements, not against an adversarial local user.
    plan["stamp"] = hashlib.sha256(json.dumps(details).encode("ascii")).hexdigest()
    return plan


def request(args: list[str]) -> dict[str, str]:
    if len(args) == 2 and args[0] == "inspect":
        return inspect_program(args[1])
    if len(args) != 3 or args[0] not in ("verify", "launch") or not args[2]:
        return {"status": "invalid"}
    action, filename, stamp = args
    plan = inspect_program(filename)
    if plan.get("stamp") != stamp:
        return {"status": "changed"}
    if action == "verify":
        # The caller retains its existing file.open backend and associations.
        return {"status": "verified"}
    if plan["status"] != "ready":
        return {"status": plan["status"]}
    subprocess.Popen(
        [plan["runner"], filename], cwd=os.path.dirname(filename),
        env={**os.environ, "WINEPREFIX": plan["prefix"]},
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        close_fds=True, start_new_session=True,
    )
    return {"status": "started"}


def main() -> None:
    try:
        reply = request(sys.argv[1:])
    except (OSError, ValueError, subprocess.SubprocessError):
        reply = {"status": "failed"}
    print(json.dumps(reply, ensure_ascii=True))


if __name__ == "__main__":
    main()
