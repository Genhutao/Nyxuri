"""Build local Nyxuri transfer files without losing Unix metadata on Windows.

By default only tracked paths are packaged, using their current working copies.
Review 'git ls-files --others --exclude-standard' before using --include-new.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import io
import os
from pathlib import Path, PurePosixPath
import posixpath
import subprocess
import sys
import tarfile
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
ARCHIVE = "Nyxuri-Linux.tar.gz"
STUDIO = "Nyxuri-Studio.html"
BUNDLE = "Nyxuri-Portable.zip"

GUIDE = """Nyxuri

中文

双击 Nyxuri-Studio.html 即可离线浏览、配置和导出。浏览器不会直接安装系统组件。
整套导出的 ZIP 中包含工程、插件方案、配置片段、壁纸和单独说明。
将导出的 Nyxuri-Desktop.zip 或解压后的 studio-project.json 拖入 Studio 即可继续编辑。

Linux 源码保存在独立的 tar.gz 中，保留脚本执行位和符号链接。
将它复制到目标 Arch 系 Linux 的新目录，在终端运行以下两条命令。

    tar -xzf Nyxuri-Linux.tar.gz
    cd Nyxuri

阅读 README.zh-CN.md，再根据需要运行 ./install.sh。安装依赖可能需要联网。
如果已有 Python 3.11+，也可直接在源码目录运行 python3 -m nyxuri list。
已有 Nyxuri 的电脑可先用 nyxuri profile plan 检查手动导出的插件方案。

English

Open Nyxuri-Studio.html locally to design and export your desktop.
Studio does not install system components. Drop your exported Nyxuri-Desktop.zip
or the extracted studio-project.json into Studio to resume on another device.

Extract the source archive in a new directory on the target Arch-based Linux machine.

    tar -xzf Nyxuri-Linux.tar.gz
    cd Nyxuri

The inner tar preserves executable scripts and symbolic links.
Review README.md before running ./install.sh. Installing dependencies may require
network access. With Python 3.11 or newer, run python3 -m nyxuri list to inspect
the plugin catalog directly from the source tree.
"""


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", *args], cwd=ROOT)


def source_paths(include_new: bool) -> dict[str, str]:
    result = {}
    for row in git("ls-files", "--stage", "-z").decode().split("\0"):
        if not row:
            continue
        metadata, name = row.split("\t", 1)
        mode, _, stage = metadata.split()
        if stage != "0" or mode not in ("100644", "100755", "120000"):
            raise ValueError(f"Unsupported Git entry for {name}")
        result[name] = mode
    if include_new:
        for name in git("ls-files", "--others", "--exclude-standard", "-z").decode().split("\0"):
            if not name:
                continue
            path = ROOT / name
            if path.is_symlink():
                raise ValueError(f"Stage the new symbolic link first: {name}")
            result[name] = "100755" if os.name == "posix" and os.access(path, os.X_OK) else "100644"
    return result


def add_source(archive: tarfile.TarFile, name: str, mode: str, timestamp: int) -> None:
    rel = PurePosixPath(name)
    if (rel.is_absolute() or ".." in rel.parts or not rel.parts
            or any(ch in name for ch in ("\\", ":", "\0"))):
        raise ValueError(f"Unsafe source path {name!r}")
    path = ROOT / name
    if not path.parent.resolve().is_relative_to(ROOT):
        raise ValueError(f"Unexpected source directory for {name!r}")
    if not path.is_symlink() and not path.exists():
        return  # deleted in the working copy
    entry = tarfile.TarInfo(f"Nyxuri/{name}")
    entry.mtime = timestamp
    if mode == "120000":
        # On Git for Windows a link can be checked out as a small text file.
        target = os.readlink(path) if path.is_symlink() else path.read_text(encoding="utf-8").rstrip("\r\n")
        resolved = posixpath.normpath(posixpath.join(rel.parent.as_posix(), target))
        if (not target or "\\" in target or ":" in target or "\0" in target or resolved.startswith("/")
                or resolved == ".." or resolved.startswith("../")):
            raise ValueError(f"Unsafe link target for {name}")
        entry.type, entry.linkname, entry.mode = tarfile.SYMTYPE, target, 0o777
        archive.addfile(entry)
        return
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"Only regular source files are allowed at {name!r}")
    data = path.read_bytes()
    if b"\r\n" in data and b"\0" not in data:
        try:
            data.decode("utf-8")
        except UnicodeDecodeError:
            pass
        else:
            data = data.replace(b"\r\n", b"\n")
    entry.size = len(data)
    entry.mode = 0o755 if mode == "100755" else 0o644
    archive.addfile(entry, io.BytesIO(data))


def build(directory: Path, *, include_new: bool = False) -> None:
    paths = source_paths(include_new)
    if "nyxuri/studio/index.html" not in paths:
        raise ValueError("Studio must be tracked or included using --include-new")
    stamp = int(git("log", "-1", "--format=%ct"))
    directory.mkdir(parents=True, exist_ok=True)
    names = (ARCHIVE, STUDIO, BUNDLE, "SHA256SUMS")
    for name in names:
        if os.path.lexists(directory / name):
            raise FileExistsError(directory / name)
    with tempfile.TemporaryDirectory(dir=directory) as wd:
        tmp = Path(wd)
        with (tmp / ARCHIVE).open("xb") as raw, gzip.GzipFile(
            fileobj=raw, filename="", mode="wb", mtime=0, compresslevel=6
        ) as stream, tarfile.open(fileobj=stream, mode="w|", format=tarfile.PAX_FORMAT) as archive:
            for name, mode in sorted(paths.items()):
                add_source(archive, name, mode, stamp)
        subprocess.run([sys.executable, "-m", "nyxuri", "profile", "studio", str(tmp / STUDIO)],
                       cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
        with zipfile.ZipFile(tmp / BUNDLE, "x") as archive:
            for name in (STUDIO, ARCHIVE, "README.txt", "LICENSE"):
                content = GUIDE.encode() if name == "README.txt" else (
                    (ROOT if name == "LICENSE" else tmp) / name).read_bytes()
                info = zipfile.ZipInfo(name)
                info.create_system = 3
                info.external_attr = 0o100644 << 16
                method = zipfile.ZIP_STORED if name == ARCHIVE else zipfile.ZIP_DEFLATED
                archive.writestr(info, content, compress_type=method)
        with zipfile.ZipFile(tmp / BUNDLE) as archive:
            problem = archive.testzip()
            if problem:
                raise ValueError(f"Damaged ZIP entry {problem}")
        lines = [f"{hashlib.sha256((tmp / n).read_bytes()).hexdigest()}  {n}\n" for n in names[:3]]
        (tmp / "SHA256SUMS").write_bytes("".join(lines).encode())
        for name in names:
            with (directory / name).open("xb") as output:
                output.write((tmp / name).read_bytes())
            print(directory / name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, nargs="?", default=ROOT / "build" / "portable")
    parser.add_argument("--include-new", action="store_true", help="also ship non-ignored untracked source files")
    args = parser.parse_args()
    build(args.output.resolve(), include_new=args.include_new)
