"""Managed file identities shared by activation, auditing and form changes."""

from __future__ import annotations

import os
from pathlib import Path

from nyxuri.deploy.atomic import hash_file
from nyxuri.deploy.manifest import ModuleManifest


def is_user_owned(rel: str, manifest: ModuleManifest) -> bool:
    """Dunder files and the entire tree under each preserve entry are private."""
    return "__custom__" in rel or any(
        rel == entry or rel.startswith(entry + "/") for entry in manifest.preserve
    )


def snapshot_files(dest: Path, manifest: ModuleManifest) -> dict[str, str]:
    """Hash managed files. Links are recorded by identity and never followed."""
    if dest.is_symlink():
        return {}
    if dest.is_file():
        return {} if is_user_owned(dest.name, manifest) else {dest.name: hash_file(dest)}

    files = {}

    for root, directories, names in os.walk(dest):
        directory = Path(root)
        prefix = directory.relative_to(dest).as_posix()
        prefix = "" if prefix == "." else prefix + "/"
        directories[:] = [d for d in directories if not is_user_owned(prefix + d, manifest)]
        for name in names:
            rel = prefix + name
            if is_user_owned(rel, manifest):
                continue
            path = directory / name
            files[rel] = "link:" + os.readlink(path) if path.is_symlink() else hash_file(path)
    return files
