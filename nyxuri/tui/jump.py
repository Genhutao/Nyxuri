"""Local, navigation-only search across the four workspaces."""

from dataclasses import dataclass
import re
import unicodedata

from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.screen import ModalScreen
from textual.widgets import Input, OptionList, Static

from nyxuri.system.i18n import TRANSLATIONS, msg
from nyxuri.system.width import display_width, pad_display, truncate_display
from nyxuri.tui.screens import CANCEL, make_hint
from nyxuri.tui.widgets import SpineList


@dataclass(frozen=True)
class Destination:
    tab: str
    section: str = ""
    uid: str = ""
    form: str = ""
    slot: str = ""
    package: str = ""


def _normalize(value: str) -> str:
    return re.sub(r"[\s./_-]+", " ", unicodedata.normalize("NFKC", value).casefold()).strip()


class JumpEntry:
    """Index the localized label and its aliases once when the overlay opens."""

    def __init__(self, target: Destination, label: str, context: str, *aliases: str):
        self.target = target
        self.label = label
        self.context = context
        self.primary = _normalize(label)
        self.keywords = _normalize(" ".join((label, context, *aliases)))

    @classmethod
    def translated(cls, target: Destination, key: str, context: str, *aliases: str):
        return cls(target, msg(key), context, *TRANSLATIONS[key].values(), *aliases)

    def row(self, width: int) -> Content:
        tag = truncate_display(self.context, width // 3)
        room = max(1, width - display_width(tag))
        label = truncate_display(self.label, max(1, room - 2))
        return Content.assemble(pad_display(label, room), (tag, "$nyx-dim"))


def matches(entries: list[JumpEntry], query: str) -> list[JumpEntry]:
    needle = _normalize(query)
    if not needle:
        return entries
    terms = needle.split()
    hits = [entry for entry in entries if all(term in entry.keywords for term in terms)]
    # Keep session order for ties, including the most recent destinations.
    return sorted(hits, key=lambda e: (
        e.primary != needle, not e.primary.startswith(needle), needle not in e.primary,
        not all(term in e.primary for term in terms),
    ))


class JumpScreen(ModalScreen):
    """Only return a destination. Running its action requires a separate input."""

    BINDINGS = [
        Binding("ctrl+c", "cancel", show=False, priority=True),
        Binding("escape,ctrl+p", "back", show=False, priority=True),
        Binding("up", "move('cursor_up')", show=False, priority=True),
        Binding("down", "move('cursor_down')", show=False, priority=True),
        Binding("pageup", "move('page_up')", show=False, priority=True),
        Binding("pagedown", "move('page_down')", show=False, priority=True),
    ]

    def __init__(self, entries: list[JumpEntry]):
        super().__init__()
        self.entries = entries
        self.results = entries

    def compose(self) -> ComposeResult:
        with Vertical(id="modal-column"):
            box = Vertical(id="box")
            box.border_title = msg("tui_jump_title")
            with box:
                with Horizontal(classes="input-row"):
                    yield Static("/ ", classes="input-prefix")
                    yield Input(placeholder=msg("tui_jump_placeholder"), compact=True, id="jump-query")
                yield SpineList([], dim_on_blur=False, id="jump-results")
                yield Static(msg("tui_jump_empty"), id="jump-empty", markup=False)
                yield make_hint(msg("tui_jump_hint"))

    def on_mount(self) -> None:
        self.query_one(Input).focus()
        self._render_results()

    def on_resize(self) -> None:
        if self.is_mounted:
            self._render_results(self.query_one(SpineList).highlighted)

    def _render_results(self, index: int | None = None) -> None:
        options = self.query_one(SpineList)
        box = self.query_one("#box")
        box.set_class(not self.results, "is-empty")
        width = max(1, box.content_size.width - 2)
        options.set_items([entry.row(width) for entry in self.results], focus=index)
        self._update_position()

    def _update_position(self) -> None:
        index = self.query_one(SpineList).highlighted
        self.query_one("#box").border_subtitle = (
            f"{index + 1} / {len(self.results)}" if index is not None and self.results else ""
        )

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        self._update_position()

    def on_input_changed(self, event: Input.Changed) -> None:
        self.results = matches(self.entries, event.value)
        self._render_results()

    def action_move(self, direction: str) -> None:
        getattr(self.query_one(SpineList), f"action_{direction}")()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        self._choose(self.query_one(SpineList).highlighted)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        self._choose(event.option_index)

    def _choose(self, index: int | None) -> None:
        if index is not None and 0 <= index < len(self.results):
            self.dismiss(self.results[index].target)

    def action_back(self) -> None:
        self.dismiss(None)

    def action_cancel(self) -> None:
        self.app.exit(CANCEL)
