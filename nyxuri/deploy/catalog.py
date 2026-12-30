"""Plugin Catalog: discovery, blueprint loading, and dependency ordering."""

from collections import deque

from nyxuri.system.env import get_env, log_msg, safe_child
from nyxuri.deploy.roots import (
    METADATA_NAMES,
    RESERVED_PREFIXES,
    decisive_roots,
    namespace_roots,
    plugin_dir,
    plugin_origin,
    plugin_root,
)
from nyxuri.deploy.manifest import ModuleManifest, load_manifest


def plugin_ids() -> list[str]:
    """Sorted ids of every directory plugin across all blueprint roots."""
    data_root = get_env().data_dir / "plugins"
    out: list[str] = []
    for root, prefix in namespace_roots():
        if not root.is_dir():
            continue
        third_party = root == data_root
        out.extend(
            prefix + p.name
            for p in root.iterdir()
            if p.is_dir()
            and not p.is_symlink()
            and p.name not in METADATA_NAMES
            and not (third_party and p.name.startswith(RESERVED_PREFIXES))
        )
    return sorted(out)


def load_plugin(plugin_id: str) -> ModuleManifest:
    for root, prefix in decisive_roots(plugin_id):
        name = plugin_id[len(prefix):]
        if name in METADATA_NAMES:
            continue
        third_party = root == get_env().data_dir / "plugins"
        if third_party and name.startswith(RESERVED_PREFIXES):
            continue
        src = safe_child(root, name)
        if src is not None and src.is_dir():
            origin = "third-party" if third_party else "official"
            m = load_manifest(src, namespace=prefix, origin=origin)
            if third_party and (m.post_install or m.post_remove):
                raise ValueError(
                    f"third-party plugin '{plugin_id}' declares lifecycle hooks "
                    "(post_install / post_remove) — not accepted in v1"
                )
            return m
    raise KeyError(f"unknown plugin: {plugin_id}")


def enable_manifests(requested: list[str], *, strict: bool = False) -> dict[str, ModuleManifest]:
    """Resolve only reachable blueprints, once per plan, in stable enable order.

    Keep the single-plugin verb's treatment of foreign dependencies. Portable
    plans are strict so an incomplete import fails before any writes.
    """
    pending = deque((uid, None) for uid in requested)
    seen: set[str] = set()
    found: dict[str, ModuleManifest] = {}
    while pending:
        uid, parent = pending.popleft()
        if uid in seen:
            continue
        seen.add(uid)
        try:
            item = load_plugin(uid)
        except (KeyError, ValueError, OSError) as exc:
            if strict:
                raise
            if parent is None:
                raise KeyError(f"unknown plugin: {uid}") from exc
            log_msg("WARN", f"'{parent}' declares undeclared dependency '{uid}' — ignored")
            continue
        found[uid] = item
        pending.extend((dep, uid) for dep in item.dependencies)
    order = resolve_order({uid: item.dependencies for uid, item in found.items()})
    return {uid: found[uid] for uid in order}


def dependency_graph() -> dict[str, list[str]]:
    graph: dict[str, list[str]] = {}
    for uid in plugin_ids():
        try:
            graph[uid] = load_plugin(uid).dependencies
        except (ValueError, OSError, KeyError):
            continue
    return graph


def resolve_order(graph: dict[str, list[str]]) -> list[str]:
    """Stable Kahn traversal in O(vertices + edges), ignoring external ids."""
    in_degree = dict.fromkeys(graph, 0)
    dependents: dict[str, list[str]] = {}
    for uid, deps in graph.items():
        for dep in dict.fromkeys(deps):
            if dep in graph:
                dependents.setdefault(dep, []).append(uid)
                in_degree[uid] += 1

    queue = deque(uid for uid, degree in in_degree.items() if not degree)
    order: list[str] = []
    while queue:
        curr = queue.popleft()
        order.append(curr)
        for uid in dependents.get(curr, ()):
            in_degree[uid] -= 1
            if in_degree[uid] == 0:
                queue.append(uid)

    if len(order) != len(graph):
        raise ValueError("Cyclic dependency detected in plugins")
    return order
