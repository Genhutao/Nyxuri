"""Portable, additive desktop plans. A plan contains choices, never payloads.

Resolve local manifests and all referenced form variants before offering any
change. Apply through the normal verbs and stop on the first failed step.
Written steps remain individually recorded and a new plan skips them.
"""

from __future__ import annotations

import base64
import hashlib
import json
import os
import re
import unicodedata
from pathlib import Path
from typing import Callable

from nyxuri.deploy import catalog, engine, forms
from nyxuri.deploy.atomic import hash_file
from nyxuri.deploy.manifest import (
    ModuleManifest, display_path, is_single_file_target, living_path, living_path_display,
)
from nyxuri.state import store
from nyxuri.system.app_catalog import load_catalog
from nyxuri.system.env import get_env, is_safe_leaf_name, safe_child
from nyxuri.system.i18n import text

MAX_BYTES = 512 * 1024
SCHEMA_VERSION = 1
STUDIO_FILENAME = "Nyxuri-Studio.html"
PROFILE_FILENAME = "nyxuri-profile.json"


def _unique(pairs: list[tuple[str, object]]) -> dict:
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError(text("方案中有重复的字段", "Duplicate field in profile"))
    return obj


def _name(value: object, field: str) -> str:
    if (not isinstance(value, str) or not is_safe_leaf_name(value)
            or "/" in value or "\\" in value
            or any(unicodedata.category(c).startswith("C") for c in value)):
        raise ValueError(text(f"无效的 {field}", f"Invalid {field}"))
    return value


def _validate(data: object) -> dict:
    if (not isinstance(data, dict) or data.keys() - {"schemaVersion", "name", "plugins"}
            or type(data.get("schemaVersion")) is not int or data["schemaVersion"] != SCHEMA_VERSION
            or not isinstance(data.get("plugins"), list) or len(data["plugins"]) > 1024):
        raise ValueError(text("方案格式或版本不支持", "Unsupported profile format or version"))
    if "name" in data:
        _name(data["name"], "name")
    seen = set()
    for item in data["plugins"]:
        if not isinstance(item, dict) or item.keys() - {"id", "form", "slots"}:
            raise ValueError(text("无效的插件条目", "Invalid plugin entry"))
        uid = _name(item.get("id"), "id")
        if uid in seen:
            raise ValueError(text(f"插件重复：{uid}", f"Duplicate plugin {uid}"))
        seen.add(uid)
        if "form" in item:
            _name(item["form"], "form")
        slots = item.get("slots", {})
        if not isinstance(slots, dict):
            raise ValueError(text(f"{uid} 的槽位无效", f"Invalid slots for {uid}"))
        for axis, choice in slots.items():
            _name(axis, "slot")
            _name(choice, "variant")
    return data


def load_profile(path: Path) -> dict:
    if not path.is_file():
        raise ValueError(text(f"找不到方案文件 {path}", f"Profile file not found at {path}"))
    with path.open("rb") as source:
        data = source.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError(text("方案超过 512 KiB", "Profile exceeds 512 KiB"))
    try:
        return _validate(json.loads(data.decode("utf-8-sig"), object_pairs_hook=_unique))
    except (UnicodeError, json.JSONDecodeError, RecursionError) as exc:
        raise ValueError(text("需要 UTF-8 编码的 JSON 方案", "Expected a UTF-8 JSON profile")) from exc


def _profile_state() -> tuple[dict, dict]:
    state = store.read_state(strict=True)
    records = state.get(store.PLUGINS_KEY, {})
    slots = state.get(store.FORMS_KEY, {})
    if not isinstance(records, dict) or not isinstance(slots, dict):
        raise ValueError(text("插件状态无法读取", "Invalid plugin state"))
    return records, slots


def _local_choices(uid: str, records: dict, overrides: dict) -> tuple[dict, dict]:
    """Accept older, sparse records. Never treat malformed data as a fresh install."""
    record = records.get(uid, {})
    slots = overrides.get(uid, {})
    error = text(f"{uid} 的本机状态无效，请检查 state.json", f"Invalid local state for {uid}. Check state.json.")
    if not isinstance(record, dict) or not isinstance(slots, dict):
        raise ValueError(error)
    if uid in records and record.get("state") not in store.PLUGIN_STATES:
        raise ValueError(error)
    files = record.get("files", {})
    if not isinstance(files, dict) or not all(
        isinstance(k, str) and isinstance(v, str) for k, v in files.items()
    ):
        raise ValueError(error)
    if record.get("vault") is not None and not isinstance(record["vault"], str):
        raise ValueError(error)
    if record.get("form") not in (None, ""):
        _name(record["form"], "form")
    for axis, choice in slots.items():
        _name(axis, "slot")
        _name(choice, "variant")
    return record, slots


def export_profile() -> dict:
    """Project only explicit enabled choices. Omit paths, sources and file hashes."""
    records, overrides = _profile_state()
    items = []
    for uid in sorted(records):
        record, slots = _local_choices(uid, records, overrides)
        if record["state"] != "enabled":
            continue
        item = {"id": uid}
        if record.get("form") and record["form"] != "default":
            item["form"] = record["form"]
        if slots:
            item["slots"] = slots
        items.append(item)
    return _validate({"schemaVersion": SCHEMA_VERSION, "plugins": items})


def _create(path: Path, data: str) -> None:
    # An exclusive create also refuses dangling symlinks and existing exports.
    with path.open("x", encoding="utf-8", newline="\n") as stream:
        stream.write(data)


def write_profile(path: Path, profile: dict) -> None:
    payload = json.dumps(_validate(profile), ensure_ascii=False, indent=2) + "\n"
    if len(payload.encode()) > MAX_BYTES:
        raise ValueError(text("方案超过 512 KiB", "Profile exceeds 512 KiB"))
    _create(path, payload)


def _packages(m: ModuleManifest) -> dict:
    return {"repo": m.packages_repo, "aur": m.packages_aur, "flatpak": m.packages_flatpak}


def _target(m: ModuleManifest, *, portable: bool = False) -> str:
    if m.is_runtime or m.is_hook_only:
        return ""
    if not portable:
        return living_path_display(m)
    # Studio is shareable. Never embed a resolved XDG directory from the host.
    target = m.target or m.id
    return target if target.startswith(("~/", "xdg:")) else f"~/.config/{target}"


def _has_forms(m: ModuleManifest) -> bool:
    return m.is_atomic and m.is_deployable and not is_single_file_target(m, catalog.plugin_dir(m.id))


def _known_slot_file(path: Path, templates: list[Path], baseline: str | None) -> bool:
    """Recognize deployed templates without parsing or rewriting a user's file."""
    current = hash_file(path)
    if not current:
        return False
    if current == baseline:
        return True
    home = os.fsencode(get_env().home)
    for source in templates:
        if source.is_symlink() or not source.is_file():
            continue
        raw, rendered = hashlib.sha256(), hashlib.sha256()
        with source.open("rb") as stream:
            for line in stream:
                raw.update(line)
                rendered.update(line.replace(b"/home/user", home))
        if current in (raw.hexdigest(), rendered.hexdigest()):
            return True
    return False


def _slot_plan(m: ModuleManifest, wanted: dict, local: dict, record: dict, *,
               enable: bool, whole: bool) -> tuple[dict, dict]:
    """Validate both explicit changes and implicit slot writes before any swap."""
    changes = {k: v for k, v in wanted.items() if enable or local.get(k) != v}
    replay = {}
    if (enable or whole) and local and m.is_atomic and m.is_deployable:
        replay = forms.slot_replays(m, local, defer_slots=frozenset(changes))
    if not wanted and not replay:
        return {}, {}
    uid = m.id
    root = catalog.plugin_dir(uid) if _has_forms(m) else None
    for axis, choice in {**wanted, **replay}.items():
        slot = m.forms.get(axis)
        variants = forms.slot_sources(root, axis, slot) if slot else {}
        if choice not in variants or not variants[choice].is_file():
            raise ValueError(text(
                f"{uid} 没有 {axis} / {choice}，请在方案中指定可用的槽位变体。",
                f"Unknown {uid} slot {axis} / {choice}. Choose an available variant in the profile.",
            ))
        if axis not in changes and axis not in replay:
            continue
        relative = slot.get("target")
        target = forms.slot_target(living_path(m, get_env().config_dir), relative)
        if enable and target is not None and not target.exists():
            target = forms.slot_target(engine.vault_dir(uid), relative)
        if target is None:
            raise ValueError(text(
                f"{uid} 的 {axis} 槽位目标无法安全替换，请检查本机文件或挂载。",
                f"Cannot safely replace {uid} slot {axis}. Check local files and mounts.",
            ))
        if target.exists():
            templates = list(variants.values())
            roots = [root]
            active = record.get("form")
            if active and active != "default":
                roots.append(forms._find_form_src(uid, active))
            for source in roots:
                if source is not None and (template := safe_child(source, *Path(relative).parts)):
                    templates.append(template)
            if not _known_slot_file(target, templates, record.get("files", {}).get(relative)):
                path = display_path(target)
                raise ValueError(text(
                    f"{uid} 的 {axis} 槽位有本地修改。请将 {path} 移到备份目录后重新预览。",
                    f"Local edits in {uid} slot {axis}. Move {path} to a backup folder and preview again.",
                ))
    return changes, replay


def plan(profile: dict) -> dict:
    """Check the entire plan against one state snapshot. No package-manager calls."""
    requested = {p["id"]: p for p in _validate(profile)["plugins"]}
    records, overrides = _profile_state()
    manifests = catalog.enable_manifests(list(requested), strict=True)
    items = []
    for uid, m in manifests.items():
        request = requested.get(uid, {})
        rec, slots = _local_choices(uid, records, overrides)
        enable = rec.get("state") != "enabled"
        form = request.get("form")
        if not form and enable and rec.get("form") not in (None, "", "default"):
            # A disabled local variant is part of the proposed deployment too.
            # If it has disappeared, refuse before any preceding plugin is touched.
            form = _name(rec["form"], "form")
        if form and (not _has_forms(m) or form not in {v[0] for v in forms.collect_forms(uid)}):
            raise ValueError(text(f"{uid} 缺少形态 {form}", f"Form {form} unavailable for {uid}"))
        if not enable and form == rec.get("form", "default"):
            form = None
        changes, replay = _slot_plan(m, request.get("slots", {}), slots, rec,
                                     enable=enable, whole=bool(form))
        items.append({
            "id": uid, "enable": enable, "form": form, "slots": changes, "replay": replay,
            "changed": bool(enable or form or changes), "dependency": uid not in requested,
            "origin": m.origin, "target": _target(m), "packages": _packages(m),
            "requires_root": m.requires_root, "system_paths": m.system_paths,
            "hook": m.post_install if enable else "",
        })
    return {"profile": profile, "items": items, "changes": sum(i["changed"] for i in items)}


def plan_lines(preview: dict) -> list[str]:
    count = preview["changes"]
    if not count:
        return [text("已符合方案，无需更改。", "Already up to date. No changes needed.")]
    lines = [text(f"将变更 {count} 个插件，其他插件保持原样。",
                  f"{count} plugin(s) will change. All others stay as they are.")]
    for item in preview["items"]:
        if not item["changed"]:
            continue
        action = text("启用", "Enable") if item["enable"] else text("调整", "Change")
        parts = [action, item["id"]]
        if item["dependency"]:
            parts.append(text("（依赖）", "(dependency)"))
        if item["origin"] == "third-party":
            parts.append(text("（第三方）", "(third-party)"))
        if item["target"]:
            parts.extend(["→", item["target"]])
        lines.append(" ".join(parts))
        if item["form"]:
            lines.append("  " + text("形态", "Form") + " · " + item["form"])
        for axis, value in item.get("replay", {}).items():
            lines.append("  " + text("恢复本机槽位", "Restore local slot") + f" · {axis} → {value}")
        lines.extend(f"  {axis} → {choice}" for axis, choice in item["slots"].items())
        if item["enable"]:
            for source, packages in item["packages"].items():
                if packages:
                    lines.append(f"  {source} · {', '.join(packages)}")
            if item["hook"]:
                lines.append("  " + text("启用脚本", "Install hook") + " · " + item["hook"])
            if item["requires_root"] or item["system_paths"]:
                lines.append("  " + text("需要管理员权限", "Requires administrative privileges")
                             + " " + ", ".join(item["system_paths"]))
    return lines


def apply(preview: dict, *, install_packages: Callable | None = None) -> list[engine.Step]:
    """Recheck the disclosed choices and execute each change at most once."""
    if os.name != "posix":
        raise OSError(text("部署桌面需要 Linux", "Desktop deployment requires Linux"))
    current = plan(preview["profile"])
    if current != preview:
        raise ValueError(text("方案或本机状态已变，请重新预览", "Local state or plan changed. Preview again."))
    steps = []
    for item in current["items"]:
        uid = item["id"]
        pending = frozenset(item["slots"])
        if item["enable"]:
            result = engine.plugin_on(uid, form=item["form"], install_packages=install_packages,
                                      defer_slots=pending)
            steps.extend(result)
            if any(not step.ok for step in result):
                break
        elif item["form"]:
            ok = forms.use_form(uid, None, item["form"], defer_slots=pending)
            steps.append(engine.Step(uid, ok, "form-applied: " + item["form"] if ok else "deploy-failed"))
            if not ok:
                break
        for axis, choice in item["slots"].items():
            ok = forms.use_form(uid, axis, choice)
            steps.append(engine.Step(uid, ok, f"form-applied: {axis} → {choice}" if ok else "deploy-failed"))
            if not ok:
                return steps
    return steps


def studio_catalog() -> list[dict]:
    """Package only bundled choices. Do not publish a user's installed inventory."""
    env = get_env()
    items = []
    for root, prefix in ((env.plugins_src, ""), (env.shell_units_src, "shell.")):
        if not root.is_dir():
            continue
        for folder in sorted(root.iterdir()):
            if folder.name in catalog.METADATA_NAMES or folder.is_symlink() or not folder.is_dir():
                continue
            uid = prefix + folder.name
            m = catalog.load_plugin(uid)
            variants = []
            if _has_forms(m) and (folder / "__forms__").is_dir():
                variants = [name for name, _, _ in forms.collect_forms(uid, official_only=True)]
            items.append({
                "id": uid, "label": m.label, "description": m.descriptions,
                "kinds": m.kinds, "category": m.category, "support": m.support,
                "dependencies": m.dependencies, "target": _target(m, portable=True), "packages": _packages(m),
                "privileged": m.requires_root, "hook": m.post_install,
                "forms": variants if len(variants) > 1 else [],
                "slots": forms.list_slots(uid) if m.forms else {},
            })
    return items


def studio_shortcuts() -> list[dict]:
    """Index annotated shortcuts in the bundled Niri reference only."""
    src = get_env().plugins_src / "niri" / "binds.kdl"
    if not src.is_file():
        return []
    entries = []
    note = ""
    for line in src.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line.startswith("//"):
            note = line[2:].strip()
            continue
        match = re.match(r"([A-Za-z0-9_+.-]+)\s+[^{}]*\{\s*([\w-]+)", line)
        if match and match[1] != "binds":
            zh, sep, en = note.partition(" / ")
            action = match[2].replace("-", " ")
            entries.append({"keys": match[1], "zh": zh if sep else action,
                            "en": en if sep else action})
        note = ""
    return entries


def write_studio(path: Path) -> None:
    root = Path(__file__).resolve().parents[1] / "studio"
    commons = get_env().repo_dir / "shell" / "commons"
    page = (root / "index.html").read_text(encoding="utf-8")
    parts = ("desktop", "store", "interface", "spatial")
    css = "\n".join((root / f"{part}.css").read_text(encoding="utf-8") for part in ("studio", *parts))
    js = (root / "studio.js").read_text(encoding="utf-8")
    modules = [commons / "SpatialScene.js"]
    modules.extend(root / f"{part}.js" for part in ("interaction", "volume", *parts, "quick"))
    js = js.replace("/* MODULES */", "\n".join(file.read_text(encoding="utf-8") for file in modules))
    shaders = commons.parent / "ui" / "shaders"
    sweep = [(shaders / kind / f"spatial_sweep.{kind}").read_text(encoding="utf-8")
             for kind in ("vert", "frag")]
    js = js.replace("/* SPATIAL_SHADERS */null", json.dumps(sweep).replace("<", "\\u003c"))
    assets = commons / "assets"

    def encoded(file: Path) -> str:
        return "data:image/webp;base64," + base64.b64encode(file.read_bytes()).decode()

    bundle = {
        "catalog": studio_catalog(),
        "shortcuts": studio_shortcuts(),
        "apps": load_catalog(),
        "styles": json.loads((assets / "style-presets.json").read_text(encoding="utf-8")),
        "banners": {name: encoded(root / "banners" / f"{name}.webp")
                    for name in ("creative", "development", "media")},
        "marks": json.loads((root / "marks.json").read_text(encoding="utf-8")),
        # Generated with the same Matugen source-color index as the Shell.
        # Bundling both modes keeps the offline editor free of native tools.
        "tones": json.loads((root / "palettes.json").read_text(encoding="utf-8")),
        "scenes": {
            key: encoded(assets / "scenes" / f"{key}.webp")
            for key in ("vesper", "dawn", "valley")
        },
    }
    data = json.dumps(bundle, ensure_ascii=False, separators=(",", ":")).replace("<", "\\u003c")
    digest = base64.b64encode(hashlib.sha256(js.encode()).digest()).decode()
    page = (page.replace("/* DIGEST */", digest).replace("/* STYLES */", css)
            .replace("/* SCRIPT */", js).replace("/* CATALOG */", data))
    _create(path, page)
