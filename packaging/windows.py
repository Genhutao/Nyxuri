"""Build an optional Windows companion using Framework CSC and the WebView2 SDK.

Nothing is installed. Pass --download-sdk for the first online build, or
--sdk <pinned.nupkg> for an entirely local build. Runtime files are copied from
a small allowlist; a browser, an SDK installation and app data are never packed.
"""

from __future__ import annotations

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from urllib.request import urlopen
import zipfile

ROOT = Path(__file__).resolve().parents[1]
VERSION = "1.0.3537.50"
SDK_FILE = f"microsoft.web.webview2.{VERSION}.nupkg"
SDK = ROOT / "build" / "windows-sdk" / SDK_FILE
SDK_URL = f"https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/{VERSION}/{SDK_FILE}"
SDK_HASH = "5ea526bbd728adda0da4d31219267e96460494a427e4894c4e09d9f320f4b9aa"
CORE = "Microsoft.Web.WebView2.Core.dll"
FORMS = "Microsoft.Web.WebView2.WinForms.dll"
RUNTIME = {
    "LICENSE.txt": "WebView2-LICENSE.txt",
    f"lib/net462/{CORE}": CORE,
    f"lib/net462/{FORMS}": FORMS,
    **{f"runtimes/win-{arch}/native/WebView2Loader.dll": f"runtimes/win-{arch}/native/WebView2Loader.dll"
       for arch in ("x86", "x64", "arm64")},
}
EXE = "Nyxuri.exe"
STUDIO = "Nyxuri-Studio.html"
ARCHIVE = "Nyxuri-Windows.zip"
FOLDER = "Nyxuri-Windows"
PAYLOAD = (EXE, STUDIO, "README.txt", "LICENSE", "NOTICE.txt", *RUNTIME.values())
MAX_SDK = 32 * 1024 * 1024


def compiler() -> Path:
    if os.name == "nt":
        for family in ("Framework64", "Framework"):
            candidate = Path(os.environ["SystemRoot"]) / "Microsoft.NET" / family / "v4.0.30319/csc.exe"
            if candidate.is_file():
                return candidate
    raise RuntimeError("Build on Windows with the .NET Framework 4.8 compiler.")


def sdk_bytes(path: Path, allow_download: bool) -> bytes:
    local = path.exists()
    if local:
        if path.stat().st_size > MAX_SDK:
            raise ValueError("SDK too large")
        content = path.read_bytes()
    else:
        if not allow_download:
            raise FileNotFoundError(f"{path} is missing. Use --download-sdk or pass --sdk PATH.")
        with urlopen(SDK_URL, timeout=60) as response:
            content = response.read(MAX_SDK + 1)
    if hashlib.sha256(content).hexdigest() != SDK_HASH:
        raise ValueError("WebView2 SDK digest mismatch. Build stopped before extracting any files.")
    if not local:
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("xb") as output:
            output.write(content)
    return content


def runtime(sdk: Path, target: Path, *, download: bool = False) -> None:
    from io import BytesIO
    with zipfile.ZipFile(BytesIO(sdk_bytes(sdk, download))) as source:
        for member, name in RUNTIME.items():
            path = target / name
            path.parent.mkdir(exist_ok=True, parents=True)
            with path.open("xb") as output:
                output.write(source.read(member))


def compile_command(folder: Path, sources: list[Path], exe: Path) -> list[str]:
    files = ROOT / "windows"
    return [str(compiler()), "/nologo", "/optimize+", "/target:winexe", "/platform:anycpu",
            "/codepage:65001", "/utf8output", "/warn:4",
            "/reference:System.Core.dll,System.Windows.Forms.dll,System.Drawing.dll,System.Web.Extensions.dll",
            f"/reference:{folder / CORE}", f"/reference:{folder / FORMS}",
            f"/resource:{folder / STUDIO},studio.html",
            f"/resource:{ROOT / 'nyxuri/studio/apps.json'},apps.json",
            f"/win32icon:{files / 'nyxuri.ico'}", f"/win32manifest:{files / 'app.manifest'}",
            f"/out:{exe}", *map(str, sources)]


def package(folder: Path, archive: Path) -> None:
    with zipfile.ZipFile(archive, "x", zipfile.ZIP_DEFLATED, compresslevel=7) as z:
        for filename in PAYLOAD:
            z.write(folder / filename, f"{FOLDER}/{filename}")
    with zipfile.ZipFile(archive) as z:
        if z.testzip() is not None:
            raise ValueError("Windows archive verification failed")


def build(directory: Path, sdk: Path = SDK, *, download: bool = False) -> None:
    compiler()
    directory.mkdir(exist_ok=True, parents=True)
    sums = "Windows-SHA256SUMS"
    for target in (FOLDER, ARCHIVE, sums):
        if os.path.lexists(directory / target):
            raise FileExistsError(directory / target)
    with tempfile.TemporaryDirectory(dir=directory) as temp:
        output = Path(temp)
        folder = output / FOLDER
        folder.mkdir()
        runtime(sdk, folder, download=download)
        subprocess.run([sys.executable, "-m", "nyxuri", "profile", "studio", str(folder / STUDIO)],
                       cwd=ROOT, check=True)
        sources = sorted((ROOT / "windows").glob("*.cs"))
        subprocess.run(compile_command(folder, sources, folder / EXE), cwd=ROOT, check=True)
        shutil.copyfile(ROOT / "LICENSE", folder / "LICENSE")
        shutil.copyfile(ROOT / "nyxuri/studio/NOTICE.txt", folder / "NOTICE.txt")
        text = (ROOT / "windows/README.txt").read_text(encoding="utf-8")
        (folder / "README.txt").write_text(text, encoding="utf-8-sig", newline="\r\n")
        package(folder, output / ARCHIVE)
        paths = [ARCHIVE, *(f"{FOLDER}/{name}" for name in PAYLOAD)]
        (output / sums).write_bytes("".join(
            f"{hashlib.sha256((output / name).read_bytes()).hexdigest()}  {name}\n" for name in paths
        ).encode())
        for target in (FOLDER, ARCHIVE, sums):
            (output / target).rename(directory / target)
            print(directory / target)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", nargs="?", type=Path, default=ROOT / "build" / "windows")
    cli.add_argument("--sdk", type=Path, default=SDK)
    cli.add_argument("--download-sdk", action="store_true",
                     help="fetch the pinned WebView2 NuGet package if missing")
    args = cli.parse_args()
    build(args.output.resolve(), args.sdk.resolve(), download=args.download_sdk)
