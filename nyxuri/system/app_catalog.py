"""Load the bundled app list without probing a package manager or the network."""

from __future__ import annotations

import json
import re
from pathlib import Path
from urllib.parse import urlsplit


CATALOG_PATH = Path(__file__).resolve().parents[1] / "studio" / "apps.json"
CATEGORIES = ("browser", "creative", "office", "development", "utilities", "communication", "media")
_FIELDS = {"id", "name", "category", "zh", "en", "tags", "website", "winget", "arch"}
_PATTERNS = {
    "id": re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*"),
    "arch": re.compile(r"[a-z0-9][a-z0-9+_.-]*"),
    "winget": re.compile(r"[A-Za-z0-9][A-Za-z0-9_+-]*(?:\.[A-Za-z0-9][A-Za-z0-9_+-]*)+"),
}
_DOMAIN = re.compile(r"(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}", re.ASCII | re.I)


def _label(value: object) -> bool:
    return isinstance(value, str) and bool(value) and value == value.strip() and value.isprintable()


def _unique(pairs: list[tuple[str, object]]) -> dict:
    row = dict(pairs)
    if len(row) != len(pairs):
        raise ValueError("Duplicate app catalog field")
    return row


def load_catalog(path: Path = CATALOG_PATH) -> list[dict]:
    """Return validated, JSON-ready entries in curated display order."""
    items = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=_unique)
    if not isinstance(items, list) or not items:
        raise ValueError("Expected a non-empty app catalog")
    seen = {key: set() for key in _PATTERNS}
    for index, item in enumerate(items, 1):
        if not isinstance(item, dict) or item.keys() != _FIELDS:
            raise ValueError(f"Invalid fields in catalog entry {index}")
        for key, pattern in _PATTERNS.items():
            value = item[key]
            if value == "" and key != "id":
                continue
            if not isinstance(value, str) or not pattern.fullmatch(value) or value.casefold() in seen[key]:
                raise ValueError(f"Invalid or repeated {key} in catalog entry {index}")
            seen[key].add(value.casefold())
        if not item["arch"] and not item["winget"]:
            raise ValueError(f"No package in catalog entry {index}")
        if item["category"] not in CATEGORIES or not all(_label(item[k]) for k in ("name", "zh", "en")):
            raise ValueError(f"Invalid description or category in catalog entry {index}")
        tags = item["tags"]
        # The first two tags double as concise Chinese and English captions.
        if not isinstance(tags, list) or len(tags) < 2 or not all(map(_label, tags)):
            raise ValueError(f"Invalid search tags in catalog entry {index}")
        site = item["website"]
        if not _label(site) or any(c.isspace() or c in "\\<>\"'" for c in site):
            raise ValueError(f"Invalid website in catalog entry {index}")
        url = urlsplit(site)
        if url.scheme != "https" or not _DOMAIN.fullmatch(url.netloc):
            raise ValueError(f"Expected a public HTTPS website in catalog entry {index}")
    return items
