"""System pane: quiet left rail and live dual-spine views."""

from pathlib import Path
import re
from typing import Any, Callable, List, Optional, Tuple

from textual.app import ComposeResult
from textual.containers import Horizontal, Vertical
from textual.content import Content
from textual.widgets import ContentSwitcher, Input, OptionList, Static

from nyxuri.system.i18n import get_lang, msg
from nyxuri.system.width import display_width, truncate_display
from nyxuri.tui.flows.profiles import PROFILE_ACTIONS, PROFILE_LABELS
from nyxuri.tui.screens import CANCEL
from nyxuri.tui.store import AppSummary, FeaturedApps, app_details
from nyxuri.tui.widgets import SpineList

_SNAP_TS_RE = re.compile(r"(?:snapshot|pre_rollback)_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})")


def _pkg_scope(query: str) -> tuple[str, str]:
    parts = query.strip().split(maxsplit=1)
    if len(parts) == 2 and parts[0] in ("repo", "aur"):
        return parts[0], parts[1]
    return "", query.strip()


def _format_snap_row(path: Path) -> Tuple[str, str, int]:
    from nyxuri.host.backup import _read_snapshot_note

    m = _SNAP_TS_RE.search(path.name)
    if m:
        y, mo, d, h, mi, _ = m.groups()
        ts = f"{y}-{mo}-{d} {h}:{mi}"
    else:
        ts = truncate_display(path.name, 16)
    try:
        note = _read_snapshot_note(path)
    except UnicodeError:
        note = ""
    try:
        count = sum(
            1 for p in path.iterdir()
            if p.name != "note.txt" and not p.name.startswith(".")
        )
    except OSError:
        count = 0
    return ts, note, count


class SystemPane(Vertical):
    """Dual vertical-spine system workspace."""

    LABELS = {
        "snap": "tui_sys_snap",
        "deps": "tui_sys_deps",
        "pkg": "tui_sys_pkg",
        "clean": "tui_sys_clean",
        "doctor": "tui_sys_doctor",
        "profile": "tui_sys_profile",
        "uninstall": "tui_sys_uninstall",
    }
    SUBS = tuple(LABELS)
    PKG_MODES = ("featured", "search", "installed")
    PKG_PLACEHOLDERS = {
        "featured": "tui_store_filter", "search": "tui_pkg_search_ph", "installed": "tui_pkg_filter_ph",
    }

    def __init__(
        self,
        session,
        *,
        on_status: Optional[Callable[[str, str], None]] = None,
        on_changed: Optional[Callable[[], None]] = None,
        on_recheck: Optional[Callable[[], None]] = None,
        on_inspect: Optional[Callable[[str], None]] = None,
        on_sub_change: Optional[Callable[[str], None]] = None,
        **kwargs,
    ):
        super().__init__(**kwargs)
        self.session = session
        self.on_status = on_status
        self.on_changed = on_changed
        self.on_recheck = on_recheck
        self.on_inspect = on_inspect
        self.on_sub_change = on_sub_change
        self._active_sub = "snap"
        self._pane_focus = "rail"  # "rail" or "content"
        self._load_timer = None
        # Snapshot state
        self._snaps: List[Path] = []
        self._snap_rows: dict[Path, Tuple[str, str, int]] = {}
        self._snap_visible: List[Path] = []
        self._snap_filtering = False
        self._snap_query = ""
        self._snap_revision = 0
        self._snap_loading = False
        self._snap_failed = False
        # Deps state
        self._deps_loaded = False
        self._deps_loading = False
        self._deps_entries: List[Tuple[str, bool, bool]] = []  # (name, installed, checked)
        self._dep_row_map: List[Optional[int]] = []
        # Pkg state
        self._pkg_mode = "featured"
        self._featured: Optional[FeaturedApps] = None
        self._featured_selection = ""
        self._pkg_search_hits: List[Tuple[str, str]] = []  # (source, name)
        self._pkg_installed_names: List[str] = []
        self._pkg_visible_installed: List[str] = []
        self._pkg_installed_width: Optional[int] = None
        self._pkg_installed_filter = ""
        self._pkg_filtering_installed = False
        self._pkg_loaded_installed = False
        self._pkg_loading_installed = False
        self._pkg_revision = 0
        self._pkg_active: Optional[str] = None
        self._pkg_pending: Optional[str] = None
        self._pkg_failed: dict[str, str] = {}
        self._pkg_filter_timer = None
        self._pkg_query = ""
        # Clean state
        self._clean_loaded = False
        self._clean_loading = False
        self._clean_tasks: List[dict] = []
        self._clean_checked: set[str] = set()
        # Doctor state
        self._doc_audit: Optional[dict[str, str]] = None
        self._doc_failed = False
        self._doc_shell = ""
        self._doc_rows: List[Tuple[str, str, str]] = []  # (kind, label, detail)
        self._last_profile: Optional[Path] = None
        self._profile_path: Optional[Path] = None
        self._busy = False

    def _rail_rows(self) -> List[Content]:
        return [Content(msg(label)) for label in self.LABELS.values()]

    def _profile_rows(self) -> List[Content]:
        return [Content(msg(label)) for label, _ in PROFILE_LABELS.values()]

    def compose(self) -> ComposeResult:
        yield Static("", classes="optical-top")
        with Horizontal(classes="split-panes pane-frame", id="sys-panes"):
            with Vertical(id="sys-rail"):
                yield SpineList(self._rail_rows(), persist_active=True, id="sys-nav")
            with Vertical(classes="right-pane", id="sys-content"):
                with ContentSwitcher(initial="sys-view-snap", id="sys-switcher"):
                    # 1. Snapshots
                    with Vertical(id="sys-view-snap"):
                        yield Static("", id="sys-snap-head", classes="pane-head", markup=False)
                        with Horizontal(classes="sys-search-row", id="snap-search-row"):
                            yield Static("/ ", classes="input-prefix")
                            yield Input("", placeholder=msg("tui_snap_filter"), compact=True, id="sys-snap-input")
                        yield SpineList([], inspect_on_click=True, id="sys-snap-list", classes="sys-list")
                        yield Static(msg("tui_snapshot_none"), id="sys-snap-empty", classes="sys-empty", markup=False)
                    # 2. Core dependencies
                    with Vertical(id="sys-view-deps"):
                        yield Static("", id="sys-deps-head", classes="pane-head", markup=False)
                        yield SpineList(
                            [],
                            click_toggles=True,
                            on_click_toggle=self.toggle_item_at,
                            id="sys-deps-list",
                            classes="sys-list",
                        )
                        yield Static(msg("tui_loading_deps"), id="sys-deps-empty", classes="sys-empty", markup=False)
                    # 3. Packages
                    with Vertical(id="sys-view-pkg"):
                        with Horizontal(classes="sys-sub-bar"):
                            yield Static(msg("tui_pkg_mode_featured"), id="pkg-tab-featured", classes="sys-mode-tab is-active", markup=False)
                            yield Static(msg("tui_pkg_mode_search"), id="pkg-tab-search", classes="sys-mode-tab", markup=False)
                            yield Static(msg("tui_pkg_mode_installed"), id="pkg-tab-installed", classes="sys-mode-tab", markup=False)
                            yield Static("", id="sys-pkg-count", markup=False)
                        with Horizontal(classes="sys-search-row", id="pkg-search-row"):
                            yield Static("", id="sys-pkg-category", markup=False)
                            yield Static("/ ", classes="input-prefix")
                            yield Input("", placeholder=msg("tui_store_filter"), compact=True, id="sys-pkg-input")
                        yield SpineList([], inspect_on_click=True, id="sys-pkg-list", classes="sys-list")
                        yield Static(msg("tui_pkg_none"), id="sys-pkg-empty", classes="sys-empty", markup=False)
                        yield AppSummary(id="sys-pkg-meta")
                    # 4. Cache clean
                    with Vertical(id="sys-view-clean"):
                        yield Static("", id="sys-clean-head", classes="pane-head", markup=False)
                        yield SpineList(
                            [],
                            click_toggles=True,
                            on_click_toggle=self.toggle_item_at,
                            id="sys-clean-list",
                            classes="sys-list",
                        )
                        yield Static(msg("tui_loading_components"), id="sys-clean-empty", classes="sys-empty", markup=False)
                    # 5. Doctor
                    with Vertical(id="sys-view-doctor"):
                        yield Static("", id="sys-doc-head", classes="pane-head")
                        yield SpineList([], inspect_on_click=True, id="sys-doc-list", classes="sys-list")
                        yield Static(msg("tui_auditing"), id="sys-doc-empty", classes="sys-empty", markup=False)
                    # 6. Profiles
                    with Vertical(id="sys-view-profile"):
                        yield Static(msg("tui_profile_header"), id="sys-profile-head", classes="pane-head", markup=False)
                        yield SpineList(self._profile_rows(), inspect_on_click=True, id="sys-profile-list")
                        yield Static(msg("tui_profile_studio_desc"), id="sys-profile-meta", markup=False)
                        yield Static("", id="sys-profile-path", markup=False)
                    # 7. Uninstall
                    with Vertical(id="sys-view-uninstall"):
                        yield Static(msg("tui_uninstall_note"), id="sys-uninstall-head", classes="pane-head", markup=False)
                        yield SpineList([
                            Content(msg("tui_uninstall_pick")),
                            Content.styled(msg("tui_uninstall_purge"), "$error"),
                        ], inspect_on_click=True, id="sys-uninstall-list", classes="sys-list")
                        yield Static(msg("tui_uninstall_pick_desc"), id="sys-uninstall-meta", markup=False)
        yield Static("", classes="optical-bottom")

    _FOOTER_HINT_KEYS = {
        "snap": "tui_foot_sys_snap",
        "deps": "tui_foot_sys_deps",
        "pkg": "tui_foot_sys_pkg",
        "clean": "tui_foot_sys_clean",
        "doctor": "tui_foot_sys_doctor",
        "profile": "tui_foot_sys_profile",
        "uninstall": "tui_foot_sys_uninstall",
    }

    def footer_hint(self) -> str:
        if self._active_sub == "snap" and self._snap_filtering:
            if self._snap_visible and getattr(self.screen.focused, "id", None) == "sys-snap-list":
                return msg("tui_snap_results_hint")
            return msg("tui_snap_filter_hint")
        if self._active_sub == "snap" and not self._snaps:
            return msg("tui_foot_sys_snap_empty")
        if self._active_sub == "pkg":
            if getattr(self.screen.focused, "id", None) == "sys-pkg-input":
                if self._pkg_mode == "featured" and self._featured:
                    if _pkg_scope(self._featured.query)[0]:
                        return msg("tui_pkg_submit_hint")
                    if not self._featured.visible:
                        return msg("tui_store_clear_hint")
                return msg("tui_pkg_submit_hint" if self._pkg_mode == "search" else "tui_store_filter_hint")
            if self._pkg_mode == "featured":
                return msg("tui_foot_sys_store")
        return msg(self._FOOTER_HINT_KEYS.get(self._active_sub, "tui_foot_system"))

    def _toast(self, kind: str, text: str) -> None:
        if self.on_status is not None and self.is_attached:
            self.on_status(kind, text)

    def _content_width(self) -> int:
        if self.is_attached and self.app.size.width:
            w = self.app.size.width
            if w < 60:
                return max(28, w - 4)
            if w < 88:
                return max(36, w - 4 - 14 - 4 - 2)
            return 66
        return 66

    def on_mount(self) -> None:
        self.query_one("#sys-nav", SpineList).set_active_index(self.SUBS.index(self._active_sub))
        self._render_snaps()
        self._sync_focus_styles()

    def on_resize(self) -> None:
        if not self.is_mounted:
            return
        self.call_after_refresh(self.query_one("#sys-nav", SpineList).scroll_to_highlight)
        if self._active_sub == "snap" and self._snaps:
            self._render_snaps()
        elif self._active_sub == "deps" and self._deps_loaded:
            self._render_deps()
        elif self._active_sub == "pkg":
            self._render_pkg_list()
        elif self._active_sub == "clean" and self._clean_loaded:
            self._render_clean()
        elif self._active_sub == "doctor":
            self._render_doctor()

    def focus_primary(self, sub: Optional[str] = None) -> None:
        if sub and sub in self.SUBS:
            self._switch_sub(sub, immediate=True)
        elif self._active_sub == "snap" and not self._snap_loading:
            self._load_snaps()
        if not self.is_mounted:
            return
        if self._pane_focus == "content":
            self._focus_content()
        else:
            self.query_one("#sys-nav", SpineList).focus()
        self._sync_focus_styles()

    def _sync_focus_styles(self) -> None:
        if not self.is_mounted:
            return
        self.query_one("#sys-content").set_class(self._pane_focus == "content", "is-focused")

    def _cancel_load_timer(self) -> None:
        if self._load_timer is not None:
            self._load_timer.stop()
            self._load_timer = None

    def _switch_sub(self, sub: str, *, immediate: bool = False) -> None:
        self._active_sub = sub
        self.query_one("#sys-switcher", ContentSwitcher).current = f"sys-view-{sub}"
        nav = self.query_one("#sys-nav", SpineList)
        idx = self.SUBS.index(sub)
        nav.set_active_index(idx)
        if nav.highlighted != idx:
            nav.highlighted = idx
        self.call_after_refresh(nav.scroll_to_highlight)
        self._cancel_load_timer()
        if immediate:
            self._ensure_sub_loaded(sub)
        else:
            self._load_timer = self.set_timer(0.12, lambda s=sub: self._load_if_active(s))
        if self.on_sub_change is not None:
            self.on_sub_change(sub)

    def _load_if_active(self, sub: str) -> None:
        self._load_timer = None
        if self.is_attached and self._active_sub == sub:
            self._ensure_sub_loaded(sub)

    def _ensure_sub_loaded(self, sub: str) -> None:
        if sub == "snap":
            self._load_snaps()
        elif sub == "deps" and not self._deps_loaded and not self._deps_loading:
            self._deps_loading = True
            self.query_one("#sys-view-deps").add_class("is-empty")
            self.run_worker(self._load_deps_worker, thread=True, exit_on_error=False)
        elif sub == "pkg":
            featured = self._pkg_mode == "featured" and self.featured_apps()
            if (featured or self._pkg_mode == "installed") and not self._pkg_loaded_installed:
                self._start_load_installed()
            self._render_pkg_list()
        elif sub == "clean" and not self._clean_loaded and not self._clean_loading:
            self._clean_loading = True
            self.query_one("#sys-view-clean").add_class("is-empty")
            self.run_worker(self._load_clean_worker, thread=True, exit_on_error=False)
        elif sub == "doctor":
            self._render_doctor()

    def _focus_content(self) -> None:
        self._pane_focus = "content"
        self._sync_focus_styles()
        if self._active_sub == "pkg" and (
            (self._pkg_mode == "search" and not self._pkg_search_hits)
            or (self._pkg_mode == "featured" and self._featured and not self._featured.visible)
        ):
            self.query_one("#sys-pkg-input", Input).focus()
            return
        list_id = {
            "snap": "#sys-snap-list",
            "deps": "#sys-deps-list",
            "pkg": "#sys-pkg-list",
            "clean": "#sys-clean-list",
            "doctor": "#sys-doc-list",
            "profile": "#sys-profile-list",
            "uninstall": "#sys-uninstall-list",
        }[self._active_sub]
        self.query_one(list_id, SpineList).focus()

    def focus_rail(self) -> None:
        self._pane_focus = "rail"
        self._sync_focus_styles()
        self.query_one("#sys-nav", SpineList).focus()

    def on_descendant_focus(self, event) -> None:
        if event.widget.id == "sys-nav":
            self._pane_focus = "rail"
        elif event.widget.id in (
            "sys-snap-list", "sys-snap-input", "sys-deps-list", "sys-pkg-list",
            "sys-pkg-input", "sys-clean-list", "sys-doc-list", "sys-profile-list", "sys-uninstall-list",
        ):
            self._pane_focus = "content"
        self._sync_focus_styles()
        if (self._snap_filtering or self._active_sub == "pkg") and self.on_sub_change is not None:
            self.on_sub_change(self._active_sub)

    def on_option_list_option_highlighted(self, event: OptionList.OptionHighlighted) -> None:
        if event.option_index != event.option_list.highlighted:
            return
        if event.option_list.id == "sys-nav":
            if 0 <= event.option_index < len(self.SUBS):
                sub = self.SUBS[event.option_index]
                if sub != self._active_sub:
                    self._switch_sub(sub)
        elif event.option_list.id == "sys-snap-list":
            self._update_snap_meta(event.option_index)
        elif event.option_list.id == "sys-pkg-list" and self._pkg_mode == "featured":
            self._update_featured_meta(event.option_index)
        elif event.option_list.id == "sys-profile-list":
            self._update_profile_meta(event.option_index)
        elif event.option_list.id == "sys-uninstall-list":
            desc_key = "tui_uninstall_purge_desc" if event.option_index == 1 else "tui_uninstall_pick_desc"
            self.query_one("#sys-uninstall-meta", Static).update(msg(desc_key))

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if self._busy:
            return
        lid = event.option_list.id
        if lid == "sys-nav":
            self._focus_content()
        elif lid == "sys-snap-list":
            self.snap_rollback()
        elif lid == "sys-deps-list":
            self._install_selected_deps()
        elif lid == "sys-pkg-list":
            self.pkg_activate(event.option_index)
        elif lid == "sys-clean-list":
            self.clean_run(dry=False)
        elif lid == "sys-doc-list":
            self.doctor_full()
        elif lid == "sys-profile-list":
            self.run_profile(event.option_index)
        elif lid == "sys-uninstall-list":
            self.run_uninstall(event.option_index)

    # --- 1. Snapshots ---------------------------------------------------------

    def _load_snaps(self) -> None:
        self._snap_revision += 1
        revision = self._snap_revision
        self._snap_loading = True
        self._snap_failed = False
        if not self._snaps:
            self._render_snaps()
        self.run_worker(lambda: self._read_snaps(revision), thread=True, exit_on_error=False)

    def _read_snaps(self, revision: int) -> None:
        from nyxuri.host.backup import get_all_backups

        try:
            rows = {path: _format_snap_row(path) for path in reversed(get_all_backups())}
        except Exception:
            rows = None
        try:
            self.app.call_from_thread(self._apply_snaps, revision, rows)
        except RuntimeError:
            pass

    def _apply_snaps(self, revision: int, rows: Optional[dict[Path, Tuple[str, str, int]]]) -> None:
        if not self.is_attached or revision != self._snap_revision:
            return
        self._snap_loading = False
        self._snap_failed = rows is None
        self._snap_rows = rows or {}
        self._snaps = list(self._snap_rows)
        self._render_snaps()

    def _render_snaps(self) -> None:
        view = self.query_one("#sys-view-snap")
        lst = self.query_one("#sys-snap-list", SpineList)
        selected = self._selected_snap()
        terms = self._snap_query.casefold().split()
        self._snap_visible = []
        for path in self._snaps:
            ts, note, _ = self._snap_rows[path]
            fields = f"{ts} {note} {path.name}".casefold()
            if all(term in fields for term in terms):
                self._snap_visible.append(path)
        if not self._snap_visible:
            if self._snap_loading:
                hint = msg("tui_snap_loading")
            elif self._snap_failed:
                hint = msg("tui_snap_failed")
            else:
                hint = msg("tui_pkg_none_filtered") if terms else msg("tui_snapshot_none")
            self.query_one("#sys-snap-empty", Static).update(hint)
            view.add_class("is-empty")
            lst.set_items([], (), None)
            self.query_one("#sys-snap-head", Static).update("")
            if self.on_sub_change is not None:
                self.on_sub_change(self._active_sub)
            return
        view.remove_class("is-empty")
        cur = self._snap_visible.index(selected) if selected in self._snap_visible else 0
        cw = self._content_width()
        rows: List[Content] = []
        for path in self._snap_visible:
            ts, note, count = self._snap_rows[path]
            cnt_col = msg("tui_snap_count", count)
            cnt_w = display_width(cnt_col)
            note_budget = cw - 16 - 4 - cnt_w
            if note and note_budget >= 8:
                note_str = truncate_display(note, note_budget)
                gap = max(2, cw - 16 - 2 - display_width(note_str) - cnt_w)
                parts: List[Any] = [ts, "  ", (note_str, "$nyx-dim"), " " * gap, (cnt_col, "$nyx-dim")]
            else:
                gap = " " * max(2, cw - 16 - cnt_w)
                parts = [ts, gap, (cnt_col, "$nyx-dim")]
            rows.append(Content.assemble(*parts))
        lst.set_items(rows, (), min(cur, len(rows) - 1))
        self._update_snap_meta(min(cur, len(rows) - 1))
        if self.on_sub_change is not None:
            self.on_sub_change(self._active_sub)

    def _update_snap_meta(self, idx: Optional[int]) -> None:
        from nyxuri.system.env import get_env

        head = self.query_one("#sys-snap-head", Static)
        if idx is None or not (0 <= idx < len(self._snap_visible)):
            head.update("")
            return
        home = str(get_env().home)
        p = str(self._snap_visible[idx])
        head.update("~" + p[len(home):] if p.startswith(home) else p)

    def _selected_snap(self) -> Optional[Path]:
        idx = self.query_one("#sys-snap-list", SpineList).highlighted
        if idx is None or not (0 <= idx < len(self._snap_visible)):
            return None
        # The host revalidates the path against managed snapshots. A numeric
        # index could move while the user is filtering or confirming.
        return self._snap_visible[idx]

    def is_snap_filtering(self) -> bool:
        return self._active_sub == "snap" and self._snap_filtering

    def _set_snap_filter(self, active: bool) -> None:
        self._snap_filtering = active
        self.query_one("#snap-search-row").display = active
        field = self.query_one("#sys-snap-input", Input)
        if active:
            field.focus()
        else:
            field.value = self._snap_query = ""
            if self._snaps:
                self.query_one("#sys-snap-list", SpineList).focus()
            else:
                self.focus_rail()
        self._render_snaps()

    def snap_create(self) -> None:
        if self._busy:
            return
        self.run_bg(self._do_snap_create)

    def _do_snap_create(self) -> None:
        from nyxuri.host import backup_configs
        from nyxuri.tui.flows.core import run_outcome_task

        note = self.session.text(msg("tui_snapshot_note"))
        if note is None:
            return
        run_outcome_task(
            self.session,
            msg("snapshot_sub_create"),
            lambda n=note: bool(backup_configs(note=n, interactive=True)),
        )
        self.post_refresh(self._load_snaps)

    def snap_rollback(self, *, keep_custom: Optional[bool] = None) -> None:
        if self._busy:
            return
        path = self._selected_snap()
        if not path:
            return
        ts, note, _ = self._snap_rows[path]
        label = f"{ts}  {note}" if note else ts
        self.run_bg(lambda: self._do_snap_rollback(str(path), keep_custom, label))

    def _do_snap_rollback(self, target: str, keep_custom: Optional[bool], label: str = "") -> None:
        from nyxuri.host import rollback_configs
        from nyxuri.tui.flows.core import run_outcome_task

        if keep_custom is None:
            choice = self.session.confirm(
                [msg("tui_snap_rollback_confirm", label or target)],
                [msg("tui_choice_cancel"), msg("tui_choice_restore"), msg("tui_choice_restore_keep")],
                default=0,
            )
            if choice not in (1, 2):
                return
            keep_custom = choice == 2
        key = "tui_snapshot_rollback_keep" if keep_custom else "snapshot_sub_rollback"
        run_outcome_task(self.session, msg(key), rollback_configs, target, keep_custom=keep_custom)
        self.session.invalidate_workshop()
        self.post_refresh(self._load_snaps)
        if self.on_changed:
            try:
                self.app.call_from_thread(self.on_changed)
            except RuntimeError:
                pass

    def snap_delete(self) -> None:
        if self._busy:
            return
        path = self._selected_snap()
        if not path:
            return
        self.run_bg(lambda: self._do_snap_delete(str(path)))

    def _do_snap_delete(self, target: str) -> None:
        from nyxuri.host import delete_backup
        from nyxuri.tui.flows.core import run_outcome_task

        run_outcome_task(self.session, msg("snapshot_sub_delete"), delete_backup, target)
        self.post_refresh(self._load_snaps)

    # --- 2. Core Dependencies -------------------------------------------------

    def _load_deps_worker(self) -> None:
        from nyxuri.system.env import CORE_DEPS
        from nyxuri.system.pkg import check_all_deps

        try:
            status_map = check_all_deps()
        except Exception:
            status_map = {}
        entries = [(d, bool(status_map.get(d)), not bool(status_map.get(d))) for d in CORE_DEPS]
        entries.sort(key=lambda e: e[1])
        try:
            self.app.call_from_thread(self._apply_deps, entries)
        except RuntimeError:
            pass

    def _apply_deps(self, entries: List[Tuple[str, bool, bool]]) -> None:
        if not self.is_attached:
            return
        self._deps_loading = False
        self._deps_loaded = True
        self._deps_entries = entries
        self._render_deps()

    def _dep_row_content(self, idx: int, cw: int) -> Content:
        name, installed, checked = self._deps_entries[idx]
        if not installed:
            mark = ("◉ ", "$success") if checked else ("◯ ", "$nyx-dim")
            return Content.assemble(mark, truncate_display(name, max(8, cw - 2)))
        return Content.assemble(("✓ ", "$success"), (truncate_display(name, max(8, cw - 2)), "$nyx-dim"))

    def _update_deps_head(self) -> None:
        head = self.query_one("#sys-deps-head", Static)
        selected = sum(1 for _, inst, c in self._deps_entries if not inst and c)
        missing = sum(1 for _, inst, _ in self._deps_entries if not inst)
        head.update(msg("tui_deps_all_ok") if missing == 0 else msg("tui_deps_meta", missing, selected))

    def _render_deps(self) -> None:
        view = self.query_one("#sys-view-deps")
        lst = self.query_one("#sys-deps-list", SpineList)
        head = self.query_one("#sys-deps-head", Static)
        if not self._deps_entries:
            self._dep_row_map = []
            view.add_class("is-empty")
            lst.set_items([], (), None)
            head.update("")
            return
        view.remove_class("is-empty")
        cur = lst.highlighted or 0
        cw = self._content_width()
        rows: List[Content] = []
        spacers: List[int] = []
        row_map: List[Optional[int]] = []
        seen_missing = False
        inserted_spacer = False
        for idx, (_name, installed, _checked) in enumerate(self._deps_entries):
            if not installed:
                seen_missing = True
            elif seen_missing and not inserted_spacer:
                spacers.append(len(rows))
                rows.append(Content(""))
                row_map.append(None)
                inserted_spacer = True
            rows.append(self._dep_row_content(idx, cw))
            row_map.append(idx)
        self._dep_row_map = row_map
        lst.set_items(rows, (), min(cur, len(rows) - 1), spacers=spacers)
        self._update_deps_head()

    def _install_selected_deps(self) -> None:
        chosen = [name for name, inst, c in self._deps_entries if not inst and c]
        if self._busy:
            return
        if not chosen:
            missing = sum(1 for _, inst, _ in self._deps_entries if not inst)
            self._toast("ok" if missing == 0 else "warn", msg("tui_deps_all_ok" if missing == 0 else "tui_deps_none_selected"))
            return

        def _work() -> None:
            from nyxuri.system.pkg import install_selected_deps
            from nyxuri.tui.flows.core import run_outcome_task

            run_outcome_task(self.session, msg("tui_step_deps"), install_selected_deps, chosen)
            self._deps_loaded = False
            self.post_refresh(lambda: self._ensure_sub_loaded("deps"))

        self.run_bg(_work)

    # --- 3. Packages ----------------------------------------------------------

    def featured_apps(self) -> List[dict]:
        """Local metadata only. Merely opening quick jump never runs pacman."""
        if self._featured is None:
            try:
                self._featured = FeaturedApps()
            except (OSError, ValueError):
                return []
        return self._featured.apps

    def focus_package(self, mode: str, package: str = "") -> None:
        if self._active_sub != "pkg" or mode not in self.PKG_MODES:
            return
        self._set_pkg_mode(mode)
        if mode == "featured" and package and self._featured:
            self._featured.category = ""
            self._featured_selection = package
            self.stop_pkg_filter()
        elif mode == "search":
            self.query_one("#sys-pkg-input", Input).focus()
        else:
            self._focus_pkg_results()

    def toggle_pkg_mode(self) -> None:
        index = self.PKG_MODES.index(self._pkg_mode)
        self._set_pkg_mode(self.PKG_MODES[(index + 1) % len(self.PKG_MODES)])
        # A hidden OptionList loses focus in Textual. Keep "v" available
        # even when cycling through an empty Search tab.
        self._focus_pkg_results()

    def _set_pkg_mode(self, mode: str) -> None:
        if mode == self._pkg_mode:
            return
        self._cancel_pkg_filter_timer()
        self._pkg_installed_width = None
        self.query_one("#sys-pkg-list", SpineList).highlighted = None
        self._pkg_mode = mode
        for name in self.PKG_MODES:
            self.query_one(f"#pkg-tab-{name}").set_class(mode == name, "is-active")
        self.query_one("#sys-pkg-category").display = mode == "featured"
        self.query_one("#pkg-search-row").display = mode != "installed" or self._pkg_filtering_installed
        inp = self.query_one("#sys-pkg-input", Input)
        inp.placeholder = msg(self.PKG_PLACEHOLDERS[mode])
        with inp.prevent(Input.Changed):
            inp.value = {
                "featured": self._featured.query if self._featured else "",
                "search": self._pkg_query,
                "installed": self._pkg_installed_filter,
            }[mode]
        self._ensure_sub_loaded("pkg")
        if self.on_sub_change is not None:
            self.on_sub_change(self._active_sub)

    def is_pkg_filtering(self) -> bool:
        if self._active_sub != "pkg":
            return False
        if self._pkg_mode == "featured":
            return bool(self._featured and (self._featured.query or self._featured.category)) or (
                self.screen.focused is self.query_one("#sys-pkg-input")
            )
        return self._pkg_mode == "installed" and self._pkg_filtering_installed

    def stop_pkg_filter(self) -> None:
        self._cancel_pkg_filter_timer()
        inp = self.query_one("#sys-pkg-input", Input)
        with inp.prevent(Input.Changed):
            inp.value = ""
        if self._pkg_mode == "featured":
            if self._featured:
                if not self._featured.query and self.screen.focused is not inp:
                    self._featured.category = ""
                self._featured.filter("")
        else:
            self._pkg_filtering_installed = False
            self._pkg_installed_filter = ""
            self.query_one("#pkg-search-row").display = False
        self._render_pkg_list()
        self._focus_pkg_results()

    def _focus_pkg_results(self) -> None:
        items = self.query_one("#sys-pkg-list", SpineList)
        if items.option_count:
            items.focus()
        else:
            self.focus_rail()

    def _choose_category(self) -> None:
        catalog = self._featured
        if self._busy or not catalog:
            return

        def _select(index: int) -> None:
            catalog.category = catalog.categories[index]
            catalog.filter(catalog.query)
            self._render_pkg_list()
            self._focus_content()

        def _work() -> None:
            index = self.session.choose(
                msg("tui_store_category"), catalog.category_choices(), catalog.categories.index(catalog.category),
            )
            if index is not None:
                self.post_refresh(lambda: _select(index))

        self.run_bg(_work)

    def _start_load_installed(self) -> None:
        # A single local query serves both the featured and installed tabs.
        # It never captures Python stdout or blocks a submitted repo/AUR query.
        if self._pkg_loading_installed:
            return
        self._pkg_loading_installed = True
        self._pkg_failed.pop("installed", None)
        revision = self._pkg_revision

        def _read() -> None:
            from nyxuri.system import pkg

            try:
                result = pkg.run(["pacman", "-Qq"], capture=True, timeout=pkg.QUERY_TIMEOUT)
                names = result.stdout.splitlines() if result.returncode == 0 else None
            except Exception:
                names = None
            self.post_refresh(lambda: self._apply_installed(revision, names))

        self.run_worker(_read, thread=True, exit_on_error=False)

    def _apply_installed(self, revision: int, names: Optional[List[str]]) -> None:
        if not self.is_attached or revision != self._pkg_revision:
            return
        self._pkg_loading_installed = False
        self._pkg_loaded_installed = names is not None
        if names is None:
            self._pkg_failed["installed"] = "pacman"
        self._pkg_installed_names = [
            name for name in names or [] if self._valid_pkg_name(name)
        ]
        if self._pkg_mode != "search":
            focused = self.screen.focused is self.query_one("#sys-pkg-list")
            self._render_pkg_list()
            if focused and self._active_sub == "pkg" and not self.query_one("#sys-pkg-list", SpineList).option_count:
                self.focus_rail()

    def _refresh_inventory(self) -> None:
        self._pkg_revision += 1
        self._pkg_loaded_installed = self._pkg_loading_installed = False
        if self._active_sub == "pkg" and self._pkg_mode != "search":
            self._ensure_sub_loaded("pkg")

    @staticmethod
    def _valid_pkg_name(name: str) -> bool:
        return bool(name) and not name.startswith("-") and name.isprintable() and not any(c.isspace() for c in name)

    def _search_pkgs(self, query: str) -> None:
        query = query.strip()
        if not query:
            self._toast("warn", msg("tui_pkg_empty_query"))
            return
        self._pkg_query = query
        self._pkg_search_hits = []
        self._set_pkg_mode("search")
        self._request_packages(query)

    def _request_packages(self, query: str) -> None:
        # Keep only the most recent submission while a previous search finishes.
        self._pkg_failed.pop("search", None)
        if self._pkg_active is None:
            self._pkg_active = query
            self.run_worker(lambda: self._read_packages(query), thread=True, exit_on_error=False)
        else:
            self._pkg_pending = query if query != self._pkg_active else None
        self._render_pkg_list()

    def _read_packages(self, query: str) -> None:
        from nyxuri.system import pkg

        scope, keyword = _pkg_scope(query)
        sources = (scope,) if scope else ("repo", "aur")
        found: List[Tuple[str, str]] = []
        failures = []
        for source in sources:
            try:
                code, lines, _ = pkg.search_result(f"{source} {keyword}")
            except Exception:
                code, lines = 1, []
            if code:
                failures.append(source)
                continue
            prefix = {"repo": "[PAC] ", "aur": "[AUR] "}.get(source, "")
            for line in lines:
                if not line.startswith(prefix):
                    continue
                name = line.removeprefix(prefix)
                if self._valid_pkg_name(name):
                    found.append((source, name))
        needle = keyword.casefold()
        found.sort(key=lambda pair: (pair[1].casefold() != needle, not pair[1].casefold().startswith(needle)))
        try:
            self.app.call_from_thread(self._apply_packages, query, found, ", ".join(failures))
        except RuntimeError:
            pass

    def _apply_packages(self, query: str, hits: List[Tuple[str, str]], failed: str) -> None:
        if not self.is_attached:
            return
        self._pkg_active = None
        if query == self._pkg_query:
            self._pkg_search_hits = hits
        if failed:
            self._pkg_failed["search"] = failed
        if self._pkg_pending is not None:
            pending, self._pkg_pending = self._pkg_pending, None
            self._request_packages(pending)
            return
        if self._pkg_mode != "search":
            return
        self._render_pkg_list()
        field = self.query_one("#sys-pkg-input", Input)
        if self._active_sub != "pkg" or self.screen.focused is not field or field.value.strip() != query:
            return
        if hits:
            self.query_one("#sys-pkg-list", SpineList).focus()
            if failed:
                self._toast("warn", msg("tui_pkg_read_failed", failed))

    def _render_featured(self, width: int) -> None:
        catalog = self._featured
        view = self.query_one("#sys-view-pkg")
        lst = self.query_one("#sys-pkg-list", SpineList)
        count = self.query_one("#sys-pkg-count", Static)
        category = self.query_one("#sys-pkg-category", Static)
        category.update(Content.assemble(("c  ", "$accent"), catalog.label, (" ▾", "$nyx-dim")) if catalog else "")
        scoped = _pkg_scope(catalog.query)[0] if catalog else ""
        if scoped or not catalog or not catalog.visible:
            view.add_class("is-empty")
            if scoped:
                message = msg("tui_store_search_source", scoped)
            else:
                message = msg("tui_store_empty" if catalog else "tui_store_unavailable")
            self.query_one("#sys-pkg-empty", Static).update(message)
            lst.set_items([])
            count.update("")
            self._update_featured_meta(None)
            return
        view.remove_class("is-empty")
        current = next(
            (i for i, app in enumerate(catalog.visible) if app["arch"] == self._featured_selection), 0,
        )
        lst.set_items(catalog.rows(width, set(self._pkg_installed_names)), focus=current)
        amount, total = len(catalog.visible), len(catalog.apps)
        count.update(f"{amount}/{total}" if amount < total else str(total))
        self._update_featured_meta(current)

    def _update_featured_meta(self, index: Optional[int]) -> None:
        app = self._featured.at(index) if self._featured else None
        status = ""
        if app:
            self._featured_selection = app["arch"]
            if not self._pkg_loaded_installed:
                status = msg("tui_store_checking" if self._pkg_loading_installed else "tui_store_unknown")
        self.query_one("#sys-pkg-meta", AppSummary).set_app(app, status)

    def _render_pkg_list(self) -> None:
        self._cancel_pkg_filter_timer()
        view = self.query_one("#sys-view-pkg")
        lst = self.query_one("#sys-pkg-list", SpineList)
        empty = self.query_one("#sys-pkg-empty", Static)
        count_w = self.query_one("#sys-pkg-count", Static)
        cw = max(1, view.size.width - 2) if view.size.width else self._content_width()
        if self._pkg_mode == "featured":
            self._render_featured(cw)
            return
        self.query_one("#sys-pkg-meta").display = False
        loading = self._pkg_active if self._pkg_mode == "search" else self._pkg_loading_installed
        if loading and (self._pkg_mode == "search" or not self._pkg_installed_names):
            view.add_class("is-empty")
            empty.update(msg("tui_loading_pkg" if self._pkg_mode == "search" else "tui_loading_installed"))
            count_w.update("")
            lst.set_items([])
            return
        failed = self._pkg_failed.get(self._pkg_mode)
        if self._pkg_mode == "search":
            if not self._pkg_search_hits:
                empty.update(msg("tui_pkg_read_failed", failed) if failed else
                             msg("tui_pkg_none") if self._pkg_query else msg("tui_pkg_search_idle"))
                view.add_class("is-empty")
                lst.set_items([], (), None)
                count_w.update("")
                return
            view.remove_class("is-empty")
            rows: List[Content] = []
            for src, name in self._pkg_search_hits:
                src_w = display_width(src)
                name_str = truncate_display(name, max(8, cw - src_w - 2))
                gap = max(2, cw - display_width(name_str) - src_w)
                rows.append(Content.assemble(name_str, " " * gap, (src, "$nyx-dim")))
            lst.set_items(rows, (), lst.highlighted)
            count_w.update(msg("tui_pkg_count_meta", len(self._pkg_search_hits)))
        else:
            needle = self._pkg_installed_filter.casefold().split()
            selected = self._current_pkg_target()
            visible = self._pkg_installed_names
            if needle:
                visible = [name for name in visible if all(term in name.casefold() for term in needle)]
            if not visible:
                self._pkg_visible_installed = []
                self._pkg_installed_width = None
                empty.update(msg("tui_pkg_read_failed", failed) if failed else
                             msg("tui_pkg_none_filtered") if needle else msg("tui_pkg_none"))
                view.add_class("is-empty")
                lst.set_items([], (), None)
                count_w.update("")
                return
            view.remove_class("is-empty")
            count_w.update("…" if loading else msg("tui_pkg_count_meta", len(visible)))
            # Reusing the mounted options preserves the scroll position and
            # avoids rebuilding thousands of rows for an unchanged refresh.
            if cw == self._pkg_installed_width and visible == self._pkg_visible_installed:
                return
            self._pkg_visible_installed = visible
            self._pkg_installed_width = cw
            rows = [Content(truncate_display(name, cw)) for name in visible]
            cur = visible.index(selected[1]) if selected and selected[1] in visible else 0
            lst.set_items(rows, (), cur)

    def _cancel_pkg_filter_timer(self) -> None:
        if self._pkg_filter_timer is not None:
            self._pkg_filter_timer.stop()
            self._pkg_filter_timer = None

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id == "sys-snap-input" and self._snap_filtering:
            self._snap_query = event.value
            self._render_snaps()
            return
        if event.input.id != "sys-pkg-input" or event.value != event.input.value:
            return
        if self._pkg_mode == "featured" and self._featured:
            self._featured.filter(event.value)
            self._render_pkg_list()
            if self.on_sub_change is not None:
                self.on_sub_change(self._active_sub)
        elif self._pkg_mode == "installed" and self._pkg_filtering_installed:
            self._pkg_installed_filter = event.value
            self._cancel_pkg_filter_timer()
            if len(self._pkg_installed_names) > 250:
                self._pkg_filter_timer = self.set_timer(0.08, self._render_pkg_list)
            else:
                self._render_pkg_list()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "sys-snap-input" and self._snap_visible:
            self.query_one("#sys-snap-list", SpineList).focus()
            return
        if event.input.id == "sys-pkg-input":
            if self._pkg_mode == "featured":
                query = event.value.strip()
                if _pkg_scope(query)[0]:
                    if self._featured:
                        self._featured.filter("")
                    self._search_pkgs(query)
                elif self._featured and self._featured.visible:
                    self._focus_pkg_results()
            elif self._pkg_mode == "installed":
                if self._pkg_filter_timer is not None:
                    self._render_pkg_list()
                if self._pkg_visible_installed:
                    self.query_one("#sys-pkg-list", SpineList).focus()
            else:
                self._search_pkgs(event.value)

    def on_click(self, event) -> None:
        wid = getattr(event.widget, "id", "") or ""
        if wid == "sys-pkg-category":
            self._choose_category()
        elif wid.startswith("pkg-tab-"):
            self.focus_package(wid.removeprefix("pkg-tab-"))

    def _current_pkg_target(self) -> Optional[Tuple[str, str]]:
        idx = self.query_one("#sys-pkg-list", SpineList).highlighted
        if idx is None:
            return None
        if self._pkg_mode == "featured" and self._featured:
            app = self._featured.at(idx)
            if app:
                return "repo", app["arch"]
        if self._pkg_mode == "search" and 0 <= idx < len(self._pkg_search_hits):
            return self._pkg_search_hits[idx]
        if self._pkg_mode == "installed" and 0 <= idx < len(self._pkg_visible_installed):
            return "installed", self._pkg_visible_installed[idx]
        return None

    def pkg_info(self) -> None:
        target = self._current_pkg_target()
        if not target or self._busy:
            return
        _, name = target
        if self._pkg_mode == "featured" and self._featured:
            app = self._featured.at(self.query_one("#sys-pkg-list", SpineList).highlighted)
            if app:
                if self._pkg_loading_installed:
                    status = msg("tui_store_checking")
                elif not self._pkg_loaded_installed:
                    status = msg("tui_store_unknown")
                else:
                    status = msg("tui_pkg_mode_installed" if name in self._pkg_installed_names else "tui_store_available")
                details = app_details(app, status)
                self.run_bg(lambda: self.session.confirm(details, [msg("tui_km_back")]))
            return

        def _work() -> None:
            from nyxuri.system import pkg
            from nyxuri.tui.flows.core import _call_with_hold

            self.session.run_task(
                msg("tui_pkg_info_step", name),
                lambda task: _call_with_hold(self.session, task, pkg.main, ["info", name]),
                hold_on_output=True,
            )

        self.run_bg(_work)

    def pkg_upgrade(self) -> None:
        if self._busy:
            return

        def _work() -> None:
            from nyxuri.tui.flows.ops import _pkg_upgrade

            _pkg_upgrade(self.session)

        self.run_bg(_work)

    def pkg_activate(self, index: Optional[int] = None) -> None:
        target = self._current_pkg_target()
        if not target or self._busy:
            return
        if index is not None and index != self.query_one("#sys-pkg-list", SpineList).highlighted:
            return
        src, name = target
        if src == "installed" and self._pkg_loading_installed:
            self._toast("warn", msg("tui_store_checking"))
            return
        featured = self._pkg_mode == "featured"
        context = []
        if featured:
            # The Installed tab is the only place that offers removal. Keep
            # browsing and details available even when pacman cannot be read.
            if not self._pkg_loaded_installed or name in self._pkg_installed_names:
                self.pkg_info()
                return
            app = self._featured.at(self.query_one("#sys-pkg-list", SpineList).highlighted)
            if not app or app["arch"] != name:
                return
            context = [app["name"], app[get_lang()], app["website"]]

        def _work() -> None:
            from nyxuri.system import pkg
            from nyxuri.tui.flows.core import run_outcome_task
            from nyxuri.tui.record import is_ok

            if src == "installed":
                if self.session.confirm(
                    [msg("tui_pkg_remove_body", name)],
                    [msg("tui_choice_cancel"), msg("tui_pkg_remove")],
                    default=0,
                ) != 1:
                    return
                from nyxuri.tui.flows.ops import _pkg_run

                res = run_outcome_task(self.session, msg("tui_pkg_remove_step", name), _pkg_run, "remove", [name])
                if is_ok(res):
                    self.post_refresh(self._refresh_inventory)
            else:
                manager = "pacman" if featured else pkg.preferred_manager()
                if src == "aur" and manager == "pacman":
                    if self.on_status:
                        self.app.call_from_thread(self.on_status, "warn", msg("tui_pkg_no_aur"))
                    return
                if self.session.confirm(
                    [msg("tui_pkg_install_confirm", name, src, manager)],
                    [msg("tui_choice_cancel"), msg("tui_ws_act_install")],
                    default=0, context=context,
                ) != 1:
                    return
                result = run_outcome_task(
                    self.session,
                    msg("tui_pkg_install_step", name),
                    pkg.install,
                    [name],
                    source=src,
                    manager=manager,
                )
                if is_ok(result):
                    self.post_refresh(self._refresh_inventory)

        self.run_bg(_work)

    # --- 4. Cache Cleaner -----------------------------------------------------

    def _load_clean_worker(self) -> None:
        from nyxuri.system import clean as c

        try:
            flat_roots = c.flatpak_cache_roots()
            measured = c.measured_roots(flat_roots)
            sizes = {p: c.du(p) for p in measured}
            tasks = c.build_tasks(sizes, flat_roots)
        except Exception:
            tasks = []
        try:
            self.app.call_from_thread(self._apply_clean, tasks)
        except RuntimeError:
            pass

    def _apply_clean(self, tasks: List[dict]) -> None:
        from nyxuri.system import clean as c

        if not self.is_attached:
            return
        self._clean_loading = False
        self._clean_loaded = True
        self._clean_tasks = tasks
        self._clean_checked = {t["key"] for t in tasks if t["key"] not in c.DEFAULT_OFF}
        self._render_clean()

    def _clean_row_content(self, t: dict, cw: int) -> Content:
        from nyxuri.system import clean as c

        checked = t["key"] in self._clean_checked
        size = int(t.get("size") or 0)
        mark = ("◉ ", "$success") if checked else ("◯ ", "$nyx-dim")
        if size:
            size_txt = c.human(size)
            size_w = display_width(size_txt)
            label_str = truncate_display(t["label"], max(10, cw - 2 - size_w - 2))
            gap = max(2, cw - 2 - display_width(label_str) - size_w)
            return Content.assemble(mark, label_str, " " * gap, (size_txt, "$nyx-dim"))
        label_str = truncate_display(t["label"], max(10, cw - 2))
        return Content.assemble(mark, label_str)

    def _update_clean_head(self) -> None:
        from nyxuri.system import clean as c

        total_sel = sum(int(t.get("size") or 0) for t in self._clean_tasks if t["key"] in self._clean_checked)
        self.query_one("#sys-clean-head", Static).update(msg("tui_clean_total", c.human(total_sel) if total_sel else "0 B"))

    def _render_clean(self) -> None:
        view = self.query_one("#sys-view-clean")
        lst = self.query_one("#sys-clean-list", SpineList)
        empty = self.query_one("#sys-clean-empty", Static)
        head = self.query_one("#sys-clean-head", Static)
        if not self._clean_tasks:
            empty.update(msg("tui_clean_empty"))
            view.add_class("is-empty")
            lst.set_items([], (), None)
            head.update("")
            return
        view.remove_class("is-empty")
        cur = lst.highlighted or 0
        cw = self._content_width()
        rows = [self._clean_row_content(t, cw) for t in self._clean_tasks]
        lst.set_items(rows, (), min(cur, len(rows) - 1))
        self._update_clean_head()

    def clean_run(self, *, dry: bool = False) -> None:
        if self._busy:
            return
        chosen = [t["key"] for t in self._clean_tasks if t["key"] in self._clean_checked]
        if not dry and not chosen:
            self._toast("warn", msg("tui_clean_none_selected"))
            return
        total_sel = sum(int(t.get("size") or 0) for t in self._clean_tasks if t["key"] in self._clean_checked)

        def _work() -> None:
            from nyxuri.system import clean as c
            from nyxuri.tui.flows.core import run_outcome_task

            if not dry:
                size_txt = c.human(total_sel) if total_sel else "0 B"
                if self.session.confirm(
                    [msg("tui_clean_confirm_body", len(chosen), size_txt)],
                    [msg("tui_choice_cancel"), msg("tui_choice_clean")],
                    default=0,
                ) != 1:
                    return
            c.reset_state()
            args = ["-n"] if dry else ["--only", ",".join(chosen)]
            run_outcome_task(self.session, msg("tui_clean_title"), c.main, args)
            if not dry:
                self._clean_loaded = False
                self.post_refresh(lambda: self._ensure_sub_loaded("clean"))

        self.run_bg(_work)

    # --- 5. Diagnostics -------------------------------------------------------

    def set_audit(self, audit: Optional[dict[str, str]]) -> None:
        self._doc_audit = audit
        self._doc_failed = audit is None
        self._doc_shell = ""
        if self._active_sub == "doctor":
            self._render_doctor()

    def _render_doctor(self) -> None:
        from nyxuri.state import store

        view = self.query_one("#sys-view-doctor")
        lst = self.query_one("#sys-doc-list", SpineList)
        audit = self._doc_audit
        if audit is None:
            self._doc_rows = []
            self.query_one("#sys-doc-head", Static).update("")
            self.query_one("#sys-doc-empty", Static).update(msg("tui_audit_failed" if self._doc_failed else "tui_auditing"))
            view.add_class("is-empty")
            lst.set_items([])
            return
        view.remove_class("is-empty")
        rows: List[Tuple[str, str, str]] = []
        synced = sum(1 for v in audit.values() if v == "Synced")
        drifted = [k for k, v in sorted(audit.items()) if v == "Drifted"]
        ghosts = [k for k, v in sorted(audit.items()) if v == "Ghost"]
        sum_parts: List[Any] = [(f"{synced} {msg('tui_ws_audit_synced')}", "$nyx-dim")]
        if drifted:
            sum_parts.extend(["   ", (msg("tui_doc_summary_drifted", len(drifted)), "$warning")])
        if ghosts:
            sum_parts.extend(["   ", (msg("tui_doc_summary_ghost", len(ghosts)), "$warning")])
        summary = Content.assemble(*sum_parts)
        if drifted or ghosts:
            for uid in drifted:
                rows.append(("warn", uid, msg("tui_ws_audit_drifted")))
            for uid in ghosts:
                rows.append(("warn", uid, msg("tui_ws_audit_ghost")))
        else:
            rows.append(("ok", msg("tui_doc_plugins"), f"{synced} {msg('tui_ws_audit_synced')}"))
        if not self._doc_shell:
            self._doc_shell = store.active_shell()
        rows.append(("ok", msg("tui_ov_shell"), self._doc_shell))
        self._doc_rows = rows
        self.query_one("#sys-doc-head", Static).update(summary)
        cw = self._content_width()
        rendered: List[Content] = []
        for k, lbl, det in self._doc_rows:
            mark = ("✓ ", "$success") if k == "ok" else ("! ", "$warning")
            det_w = display_width(det)
            lbl_str = truncate_display(lbl, max(8, cw - 2 - det_w - 2))
            gap = max(2, cw - 2 - display_width(lbl_str) - det_w)
            det_style = "$warning" if k == "warn" else "$nyx-dim"
            rendered.append(Content.assemble(mark, lbl_str, " " * gap, (det, det_style)))
        lst.set_items(rendered, (), lst.highlighted)

    def doctor_full(self) -> None:
        if self._busy:
            return
        from nyxuri.tui.flows.ops import doctor

        self.run_bg(lambda: doctor(self.session))

    def doctor_bug(self) -> None:
        if self._busy:
            return
        from nyxuri.tui.flows.ops import bug

        self.run_bg(lambda: bug(self.session))

    # --- 6. Profiles ----------------------------------------------------------

    def focus_profile_action(self, action: str) -> None:
        if self._active_sub == "profile" and action in PROFILE_ACTIONS:
            self.query_one("#sys-profile-list", SpineList).highlighted = PROFILE_ACTIONS.index(action)
            self._focus_content()

    def _update_profile_meta(self, index: int) -> None:
        action = PROFILE_ACTIONS[index]
        self.query_one("#sys-profile-meta", Static).update(msg(PROFILE_LABELS[action][1]))
        last = self._profile_path if action == "studio" else self._last_profile
        self.query_one("#sys-profile-path", Static).update(str(last) if last else "")

    def run_profile(self, index: int) -> None:
        if self._busy or not 0 <= index < len(PROFILE_ACTIONS):
            return
        action = PROFILE_ACTIONS[index]

        def _work() -> None:
            from nyxuri.tui.flows.profiles import profile_action

            path, changed = profile_action(self.session, action, self._last_profile)
            if path:
                self.post_refresh(lambda: self._profile_done(action, path, changed))

        self.run_bg(_work)

    def _profile_done(self, action: str, path: Path, changed: bool) -> None:
        if action == "studio":
            self._profile_path = path
        else:
            self._last_profile = path
        self._update_profile_meta(self.query_one("#sys-profile-list", SpineList).highlighted or 0)
        if action in ("studio", "export"):
            self._toast("ok", msg("tui_profile_saved", path.name))
        if changed and self.on_changed is not None:
            self.on_changed()

    # --- 7. Uninstall ---------------------------------------------------------

    def run_uninstall(self, index: int) -> None:
        if self._busy or index not in (0, 1):
            return

        def _work() -> None:
            from nyxuri.host import uninstall_nyxuri
            from nyxuri.tui.flows.core import run_outcome_task

            run_outcome_task(self.session, msg("tui_uninstall_title"), uninstall_nyxuri, "" if index == 0 else "all")
            self.session.invalidate_workshop()
            if self.on_changed:
                try:
                    self.app.call_from_thread(self.on_changed)
                except RuntimeError:
                    pass

        self.run_bg(_work)

    # --- Shared actions delegated from WorkspaceScreen ------------------------

    def toggle_item_at(self, row_idx: Optional[int]) -> None:
        if row_idx is None:
            return
        cw = self._content_width()
        if self._active_sub == "deps":
            if not (0 <= row_idx < len(self._dep_row_map)):
                return
            idx = self._dep_row_map[row_idx]
            if idx is None or not (0 <= idx < len(self._deps_entries)):
                return
            n, inst, chk = self._deps_entries[idx]
            if inst:
                return
            self._deps_entries[idx] = (n, inst, not chk)
            self.query_one("#sys-deps-list", SpineList).set_row(row_idx, self._dep_row_content(idx, cw))
            self._update_deps_head()
        elif self._active_sub == "clean":
            if 0 <= row_idx < len(self._clean_tasks):
                task = self._clean_tasks[row_idx]
                key = task["key"]
                if key in self._clean_checked:
                    self._clean_checked.discard(key)
                else:
                    self._clean_checked.add(key)
                self.query_one("#sys-clean-list", SpineList).set_row(row_idx, self._clean_row_content(task, cw))
                self._update_clean_head()

    def toggle_current_item(self) -> None:
        if self._active_sub == "deps":
            self.toggle_item_at(self.query_one("#sys-deps-list", SpineList).highlighted)
        elif self._active_sub == "clean":
            self.toggle_item_at(self.query_one("#sys-clean-list", SpineList).highlighted)

    def cursor(self, direction: str) -> None:
        if self._pane_focus == "rail":
            getattr(self.query_one("#sys-nav", SpineList), f"action_cursor_{direction}")()
            return
        lid = {
            "snap": "#sys-snap-list",
            "deps": "#sys-deps-list",
            "pkg": "#sys-pkg-list",
            "clean": "#sys-clean-list",
            "doctor": "#sys-doc-list",
            "profile": "#sys-profile-list",
            "uninstall": "#sys-uninstall-list",
        }[self._active_sub]
        getattr(self.query_one(lid, SpineList), f"action_cursor_{direction}")()

    def handle_enter(self) -> None:
        if self._pane_focus == "rail":
            self._focus_content()
            return
        if self._active_sub == "deps":
            self._install_selected_deps()
        elif self._active_sub == "clean":
            self.clean_run(dry=False)
        elif self._active_sub == "snap":
            self.snap_rollback()
        elif self._active_sub == "pkg":
            if isinstance(self.screen.focused, Input):
                return
            self.pkg_activate()
        elif self._active_sub == "doctor":
            self.doctor_full()
        elif self._active_sub == "profile":
            self.run_profile(self.query_one("#sys-profile-list", SpineList).highlighted or 0)
        elif self._active_sub == "uninstall":
            idx = self.query_one("#sys-uninstall-list", SpineList).highlighted
            if idx is not None:
                self.run_uninstall(idx)

    def dispatch_key(self, key: str) -> bool:
        """Handle sub-view specific single-letter keys; return True if consumed."""
        if isinstance(self.screen.focused, Input):
            return False
        if key == "tab":
            if self._pane_focus == "rail":
                self._focus_content()
            else:
                self.focus_rail()
            return True
        if self._active_sub == "snap":
            if key == "slash":
                self._set_snap_filter(True)
                return True
            if key == "R":
                self._load_snaps()
                return True
            if key == "c":
                self.snap_create()
                return True
            if key == "r":
                self.snap_rollback()
                return True
            if key == "x":
                self.snap_delete()
                return True
        elif self._active_sub == "clean":
            if key == "n":
                self.clean_run(dry=True)
                return True
            if key == "r":
                self._clean_loaded = False
                self._ensure_sub_loaded("clean")
                return True
        elif self._active_sub == "pkg":
            if key == "v":
                self.toggle_pkg_mode()
                return True
            if key == "c" and self._pkg_mode == "featured":
                self._choose_category()
                return True
            if key == "R" and self._pkg_mode != "search":
                if not self._pkg_loading_installed:
                    self._refresh_inventory()
                return True
            if key == "slash":
                inp = self.query_one("#sys-pkg-input", Input)
                if self._pkg_mode == "installed":
                    self._pkg_filtering_installed = True
                    self.query_one("#pkg-search-row").display = True
                    inp.placeholder = msg("tui_pkg_filter_ph")
                    inp.value = self._pkg_installed_filter
                inp.focus()
                return True
            if key == "i":
                self.pkg_info()
                return True
            if key == "U":
                self.pkg_upgrade()
                return True
        elif self._active_sub == "doctor":
            if key == "r" and self.on_recheck is not None:
                self.on_recheck()
                return True
            if key == "d" and self.on_inspect is not None:
                idx = self.query_one("#sys-doc-list", SpineList).highlighted
                if idx is not None and 0 <= idx < len(self._doc_rows):
                    kind, label, _ = self._doc_rows[idx]
                    if kind == "warn":
                        self.on_inspect(label)
                return True
            if key == "b":
                self.doctor_bug()
                return True
            if key == "f":
                self.doctor_full()
                return True
        return False

    def run_bg(self, fn: Callable[[], None]) -> None:
        self._busy = True
        self.run_worker(lambda: self._bg_wrap(fn), thread=True, exit_on_error=False)

    def _bg_wrap(self, fn: Callable[[], None]) -> None:
        from nyxuri.tui.flows.core import Cancelled, LoadingAborted, report_worker_error

        try:
            fn()
        except LoadingAborted:
            return
        except Cancelled:
            try:
                self.app.call_from_thread(self.app.exit, CANCEL)
            except RuntimeError:
                pass
        except Exception as exc:
            report_worker_error(self, exc)
        finally:
            self._busy = False

    def post_refresh(self, fn: Callable[[], None]) -> None:
        try:
            self.app.call_from_thread(fn)
        except RuntimeError:
            pass

    def refresh_labels(self) -> None:
        active_idx = self.SUBS.index(self._active_sub)
        nav = self.query_one("#sys-nav", SpineList)
        nav.set_items(self._rail_rows(), (), active_idx)
        nav.set_active_index(active_idx)
        self.query_one("#pkg-tab-featured", Static).update(msg("tui_pkg_mode_featured"))
        self.query_one("#pkg-tab-search", Static).update(msg("tui_pkg_mode_search"))
        self.query_one("#pkg-tab-installed", Static).update(msg("tui_pkg_mode_installed"))
        self.query_one("#sys-pkg-input", Input).placeholder = msg(self.PKG_PLACEHOLDERS[self._pkg_mode])
        self.query_one("#sys-snap-empty", Static).update(msg("tui_snapshot_none"))
        self.query_one("#sys-snap-input", Input).placeholder = msg("tui_snap_filter")
        profile_list = self.query_one("#sys-profile-list", SpineList)
        profile_list.set_items(self._profile_rows(), focus=profile_list.highlighted)
        self.query_one("#sys-profile-head", Static).update(msg("tui_profile_header"))
        self._update_profile_meta(profile_list.highlighted or 0)
        if not self._deps_loaded:
            self.query_one("#sys-deps-empty", Static).update(msg("tui_loading_deps"))
        if not self._clean_loaded:
            self.query_one("#sys-clean-empty", Static).update(msg("tui_loading_components"))
        else:
            self.query_one("#sys-clean-empty", Static).update(msg("tui_clean_empty"))
        uninstall_list = self.query_one("#sys-uninstall-list", SpineList)
        u_idx = uninstall_list.highlighted if uninstall_list.highlighted in (0, 1) else 0
        uninstall_list.set_items([
            Content(msg("tui_uninstall_pick")),
            Content.styled(msg("tui_uninstall_purge"), "$error"),
        ], (), u_idx)
        self.query_one("#sys-uninstall-head", Static).update(msg("tui_uninstall_note"))
        desc_key = "tui_uninstall_purge_desc" if u_idx == 1 else "tui_uninstall_pick_desc"
        self.query_one("#sys-uninstall-meta", Static).update(msg(desc_key))
        if self._active_sub == "snap" or self._snaps:
            self._render_snaps()
        if self._deps_loaded:
            self._render_deps()
        self._render_pkg_list()
        if self._clean_loaded:
            self._render_clean()
        if self._active_sub == "doctor":
            self._render_doctor()
