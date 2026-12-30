"""Offline Arch selections shared with the Studio app catalogue."""

from __future__ import annotations

from collections import Counter
from textwrap import shorten
import unicodedata

from textual.content import Content
from textual.widgets import Static

from nyxuri.system.app_catalog import CATEGORIES, load_catalog
from nyxuri.system.i18n import TRANSLATIONS, get_lang, msg
from nyxuri.system.width import display_width, pad_display, truncate_display


_CATEGORY_LABELS = {
    "": "tui_flt_all",
    "browser": "tui_store_browser",
    "creative": "tui_store_creative",
    "office": "tui_store_office",
    "development": "tui_store_development",
    "utilities": "tui_store_utilities",
    "communication": "tui_store_communication",
    "media": "tui_store_media",
}


def _normalize(text: str) -> str:
    return unicodedata.normalize("NFKC", text).casefold()


def _keywords(app: dict) -> str:
    category = app["category"]
    return _normalize(" ".join((
        app["id"], app["name"], app["arch"], category,
        *TRANSLATIONS[_CATEGORY_LABELS[category]].values(),
        *app["tags"], app["zh"], app["en"],
    )))


def _caption_width(app: dict, lang: str) -> int:
    status = TRANSLATIONS["tui_pkg_mode_installed"][lang]
    category = TRANSLATIONS[_CATEGORY_LABELS[app["category"]]][lang]
    caption = app["tags"][0 if lang == "zh" else 1]
    return display_width(caption) + max(display_width(status), display_width(category))


class FeaturedApps:
    """Load once on first visit. All filtering stays local, in either language."""

    def __init__(self):
        self.apps = [app for app in load_catalog() if app["arch"]]
        self._index = {app["arch"]: _keywords(app) for app in self.apps}
        # Compute the space needed by the complete catalogue, so the columns
        # don't move when a filter or the installed inventory changes.
        self._name_width = max((display_width(app["name"]) for app in self.apps), default=0) + 3
        self._table_width = {
            lang: self._name_width + 2 + max((_caption_width(app, lang) for app in self.apps), default=0)
            for lang in ("en", "zh")
        }
        self.counts = Counter(app["category"] for app in self.apps)
        self.counts[""] = len(self.apps)
        self.categories = ("", *(key for key in CATEGORIES if self.counts[key]))
        self.category = ""
        self.query = ""
        self.visible = self.apps

    @property
    def label(self) -> str:
        return msg(_CATEGORY_LABELS[self.category])

    def category_choices(self) -> list[str]:
        labels = [msg(_CATEGORY_LABELS[key]) for key in self.categories]
        width = max(map(display_width, labels)) + 3
        return [
            f"{pad_display(label, width)}{self.counts[key]:>2}"
            for key, label in zip(self.categories, labels)
        ]

    def filter(self, query: str) -> None:
        self.query = query
        needle = _normalize(query).strip()
        terms = needle.split()
        self.visible = [
            app for app in self.apps
            if (not self.category or app["category"] == self.category)
            and all(term in self._index[app["arch"]] for term in terms)
        ]
        if needle:
            self.visible.sort(key=lambda app: (
                needle not in (_normalize(app["name"]), app["arch"]),
                not _normalize(app["name"]).startswith(needle),
            ))

    def at(self, index: int | None) -> dict | None:
        if index is not None and 0 <= index < len(self.visible):
            return self.visible[index]
        return None

    def rows(self, width: int, installed: set[str]) -> list[Content]:
        rows = []
        lang = get_lang()
        wide = width >= self._table_width[lang]
        for app in self.visible:
            present = app["arch"] in installed
            purpose = app["tags"][0 if lang == "zh" else 1]
            tag = "" if self.category else msg(_CATEGORY_LABELS[app["category"]])
            state = msg("tui_pkg_mode_installed") if present else tag
            style = "$success" if present else "$nyx-dim"
            if wide:
                # Keep the first two columns aligned through filtering and
                # language switches. In a category the final column is status only.
                room = width - self._name_width - display_width(state)
                rows.append(Content.assemble(
                    pad_display(app["name"], self._name_width),
                    (pad_display(purpose, room), "$nyx-dim"), (state, style),
                ))
            else:
                state = truncate_display(state if present else purpose, width // 2)
                room = width - display_width(state)
                name = truncate_display(app["name"], max(1, room - 2))
                rows.append(Content.assemble(pad_display(name, room), (state, style)))
        return rows


class AppSummary(Static):
    """Keep the repository visible and respect the actual number of detail lines."""

    def __init__(self, **kwargs):
        super().__init__("", markup=False, **kwargs)
        self._entry: dict | None = None
        self._notice = ""

    def set_app(self, app: dict | None, notice: str = "") -> None:
        self._entry = app
        self._notice = notice
        self.display = app is not None
        self._render_summary()

    def on_resize(self) -> None:
        self._render_summary()

    def _render_summary(self) -> None:
        app = self._entry
        width, lines = self.content_size
        if not app or not width or not lines:
            return
        source = "repo / " + app["arch"]
        room = width - display_width(source) - 3
        header = Content.assemble(
            (truncate_display(app["name"], room), "$foreground bold"),
            ("   " + source, "$nyx-dim"),
        ) if room >= 4 else Content(truncate_display(source, width))
        if lines == 1:
            self.update(truncate_display(self._notice, width) if self._notice else header)
            return
        capacity = width if lines == 2 or self._notice else max(width, 2 * width - 8)
        if get_lang() == "en":
            description = shorten(app["en"], width=capacity, placeholder="…")
        else:
            description = truncate_display(app["zh"], capacity)
        if self._notice:
            detail = description + "\n" if lines > 2 else ""
            self.update(Content.assemble(header, "\n", detail, (truncate_display(self._notice, width), "$nyx-dim")))
        else:
            self.update(Content.assemble(header, "\n", description))


def app_details(app: dict, status: str) -> list[str]:
    return [
        f'{app["name"]}   ·   {msg(_CATEGORY_LABELS[app["category"]])}',
        app[get_lang()],
        f'repo / {app["arch"]}   ·   {status}',
        app["website"],
    ]
