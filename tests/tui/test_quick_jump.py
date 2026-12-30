"""Headless navigation, cache and worker/terminal hand-off regressions."""

import asyncio
from contextlib import contextmanager
import os
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, call, patch

from tests.utils import TempEnv


class TestWorkspace(unittest.TestCase):
    def setUp(self):
        from nyxuri.system import i18n

        self.env = self.enterContext(TempEnv())
        self.enterContext(patch.dict(os.environ, USERPROFILE=str(self.env.home)))
        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        self.enterContext(patch("nyxuri.state.store.is_onboarded", return_value=True))
        self.enterContext(patch("nyxuri.state.store.set_saved_lang"))
        self.enterContext(patch("nyxuri.host.theme.mode_from_system", return_value="dark"))
        shell = SimpleNamespace(probe_running_shell=lambda: ("nyxuri-shell", 101))
        self.enterContext(patch("nyxuri.host.shell", shell, create=True))
        self.audit = self.enterContext(patch("nyxuri.deploy.engine.audit_plugins", return_value={"niri": "Drifted"}))

    def test_ranking_understands_both_languages_and_word_order(self):
        from nyxuri.tui.jump import Destination, JumpEntry, matches

        entries = [
            JumpEntry(Destination("forms"), "kitty / transparent", "Forms"),
            JumpEntry(Destination("plugins"), "kitty", "Plugins"),
            JumpEntry.translated(Destination("system", "snap"), "tui_sys_snap", "System"),
        ]
        self.assertEqual(matches(entries, "ＫＩＴＴＹ")[0], entries[1])
        self.assertEqual(matches(entries, "  trans  kit "), entries[:1])
        self.assertEqual(matches(entries, "快照"), entries[2:])
        self.assertEqual(matches(entries, "no-such-page"), [])

    def test_jump_is_navigation_only_and_preserves_context_on_cancel(self):
        from nyxuri.tui.app import CANCEL, NyxuriApp
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.jump import JumpScreen
        from nyxuri.tui.system_pane import SystemPane
        from nyxuri.tui.workshop import PluginsPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(80, 24)) as pilot:
                ws = app.screen
                plugins = ws.query_one(PluginsPane)
                forms = ws.query_one(FormsPane)
                system = ws.query_one(SystemPane)
                forms.on_action = plugins.on_action = Mock()
                with patch.object(system, "run_uninstall") as uninstall:
                    await pilot.press("slash", *"uninst", "enter")
                    self.assertEqual((ws.active_tab, system._active_sub), ("system", "uninstall"))
                    uninstall.assert_not_called()
                await pilot.press("ctrl+p", *"shell.la", "enter")
                self.assertEqual((ws.active_tab, plugins._selected_uid()), ("plugins", "shell.launcher"))
                await pilot.press("ctrl+p", *"trans", "space", *"kit", "enter")
                self.assertEqual((ws.active_tab, ws.focused.id), ("forms", "forms-items"))
                self.assertEqual(forms._selected_right_entry()["name"], "transparent")
                forms.on_action.assert_not_called()
                await pilot.press("L", "ctrl+p")
                self.assertIsInstance(app.screen, JumpScreen)
                self.assertEqual(app.screen.results[0].target.form, "transparent")
                self.assertEqual(app.screen.results[0].context, "形态")
                await pilot.press(*"zzz", "enter")
                self.assertEqual(app.screen.results, [])
                self.assertTrue(app.screen.query_one("#jump-empty").display)
                await pilot.press("escape")
                self.assertIs(app.screen, ws)
                self.assertEqual(ws.focused.id, "forms-items")
                await pilot.press("ctrl+p", "ctrl+c")
            self.assertEqual(app.return_value, CANCEL)

        asyncio.run(drive())

    def test_jump_slot_keyboard_and_mouse_on_small_terminals(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.jump import JumpScreen
        from nyxuri.tui.widgets import SpineList

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(104, 34)) as pilot:
                ws = app.screen
                forms = ws.query_one(FormsPane)
                forms.on_action = Mock()
                forms._slots_cache["kitty"] = {"font": {"default": "mono", "variants": ["mono", "serif"]}}
                await pilot.press("ctrl+p", *"font", "down")
                self.assertIsInstance(app.screen, JumpScreen)
                for w, h in [(160, 45), (80, 24), (56, 30), (44, 14)]:
                    await pilot.resize_terminal(w, h)
                    await pilot.pause()
                    box = app.screen.query_one("#box").region
                    options = app.screen.query_one(SpineList)
                    self.assertLessEqual(box.right, w)
                    self.assertLessEqual(box.bottom, h)
                    self.assertGreaterEqual(options.region.height, 2)
                    self.assertEqual(options.highlighted, 1)
                await pilot.click(options, offset=(3, 1))
                await pilot.pause()
                self.assertEqual((ws.active_tab, forms._current_app), ("forms", "kitty"))
                self.assertEqual(forms._selected_right_entry()["name"], "serif")
                self.assertIn(("kitty", "font"), forms._expanded_slots)
                forms.on_action.assert_not_called()

        asyncio.run(drive())

    def test_submit_filter_allows_navigation_and_reediting(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.workshop import PluginsPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(104, 34)) as pilot:
                ws = app.screen
                await pilot.press("3", "slash", *"kitty", "enter", "left")
                self.assertEqual(ws.focused.id, "forms-apps")
                await pilot.press("slash")
                self.assertEqual((ws.focused.id, ws.focused.value), ("filter-input", "kitty"))
                await pilot.press("enter", "escape")
                self.assertFalse(ws.query_one(FormsPane).is_filtering())
                await pilot.press("2", "slash", *"niri", "enter")
                await pilot.pause()
                self.assertEqual(ws.focused.id, "plugins-list")
                await pilot.press("slash")
                await pilot.pause()
                self.assertEqual((ws.focused.id, ws.focused.value), ("filter-input", "niri"))
                await pilot.press("ctrl+p", *"kitty", "enter")
                pane = ws.query_one(PluginsPane)
                self.assertFalse(pane.is_filtering())
                self.assertEqual(pane._selected_uid(), "kitty")
                self.assertFalse(pane.query_one("#plugins-left").has_class("filtering"))

        asyncio.run(drive())

    def test_local_navigation_does_not_rescan_or_reaudit(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.workspace import OverviewPane
        from nyxuri.tui.workshop import PluginsPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(104, 34)) as pilot:
                ws = app.screen
                pane = ws.query_one(PluginsPane)
                overview = ws.query_one(OverviewPane)
                await app.workers.wait_for_complete()
                self.assertEqual(overview._issues, [("niri", "Drifted")])
                self.audit.assert_called_once_with()
                with (
                    patch("nyxuri.tui.workshop.load_repos_snapshot") as repos,
                    patch("nyxuri.deploy.catalog.plugin_ids") as ids,
                    patch("nyxuri.deploy.repos.refresh_repo") as refresh,
                ):
                    await pilot.press("2")
                    for _ in range(10):
                        pane.cycle_tab(1)
                    await pilot.press("down", "down", "ctrl+p", *"repo", "enter")
                    self.assertEqual(pane.active_tab(), "repos")
                    repos.assert_not_called()
                    ids.assert_not_called()
                    refresh.assert_not_called()
                self.audit.return_value = {"kitty": "Ghost"}
                pane.focus_primary("kitty")
                await pilot.press("r")
                await app.workers.wait_for_complete()
                self.assertEqual(self.audit.call_count, 2)
                self.assertEqual(overview._issues, [("kitty", "Ghost")])
                pane._apply_loaded({}, pane._audit_revision - 1)
                self.assertEqual(overview._issues, [("kitty", "Ghost")])

        asyncio.run(drive())

    def test_failed_workers_release_each_pane_and_end_the_spinner(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.forms import FormsPane
        from nyxuri.tui.system_pane import SystemPane
        from nyxuri.tui.widgets import ToastFooter
        from nyxuri.tui.workspace import OverviewPane
        from nyxuri.tui.workshop import PluginsPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test():
                ws = app.screen
                overview = ws.query_one(OverviewPane)
                plugins = ws.query_one(PluginsPane)
                forms = ws.query_one(FormsPane)
                system = ws.query_one(SystemPane)
                footer = ws.query_one(ToastFooter)
                fail = Mock(side_effect=OSError("private details"))
                plugins.on_action = forms.on_action = fail
                actions = [
                    (overview, overview._toggle_theme),
                    (plugins, lambda: plugins._dispatch("doctor", "kitty")),
                    (forms, lambda: forms._dispatch("apply", "kitty", "transparent")),
                    (system, lambda: system.run_bg(fail)),
                ]
                with (
                    patch("nyxuri.tui.flows.install.toggle_theme_inline", fail),
                    patch.object(footer, "show_toast", wraps=footer.show_toast) as shown,
                ):
                    for pane, action in actions:
                        shown.reset_mock()
                        ws.begin_inline("Updating")
                        action()
                        await app.workers.wait_for_complete()
                        self.assertFalse(pane._busy)
                        self.assertIsNone(footer._spin_delay_timer)
                        self.assertIsNone(footer._spin_timer)
                        # The message may already have faded after a slow refresh.
                        shown.assert_called_once()
                        kind, status = shown.call_args.args
                        self.assertEqual(kind, "fail")
                        self.assertIn("failed", status.casefold())
                        self.assertNotIn("private details", status)
                self.assertEqual(fail.call_count, 4)

        asyncio.run(drive())

    def test_suspend_does_not_block_the_worker_before_its_yield(self):
        from nyxuri.tui.app import NyxuriApp

        app = NyxuriApp()
        app._driver = SimpleNamespace(can_suspend=True)
        events = []

        @contextmanager
        def suspend():
            events.append("suspended")
            yield
            events.append("resumed")

        def enqueue(callback):
            thread = threading.Thread(target=callback, daemon=True)
            thread.start()
            self.addCleanup(thread.join, 2)
            return True

        with patch.object(app, "call_later", enqueue), patch.object(app, "suspend", suspend):
            with self.assertRaisesRegex(OSError, "editor"):
                with app.suspend_from_worker():
                    events.append("editor")
                    raise OSError("editor")
        self.assertEqual(events, ["suspended", "editor", "resumed"])
        self.assertFalse(app._pending_waits)

    def test_suspend_through_the_live_message_pump(self):
        from nyxuri.tui.app import NyxuriApp

        async def drive():
            app = NyxuriApp()
            async with app.run_test():
                transitions = []

                @contextmanager
                def suspend():
                    transitions.append("suspend")
                    yield
                    transitions.append("resume")

                def worker():
                    with app.suspend_from_worker():
                        transitions.append("edit")

                def unlock_regression():
                    # An event loop blocked in suspend cannot run asyncio's timeout.
                    transitions.append("timeout")
                    for wait in list(app._pending_waits):
                        wait.set()

                watchdog = threading.Timer(10, unlock_regression)
                watchdog.start()
                try:
                    with (
                        patch.object(type(app._driver), "can_suspend", True),
                        patch.object(app, "suspend", suspend),
                    ):
                        await asyncio.to_thread(worker)
                finally:
                    watchdog.cancel()
                self.assertEqual(transitions, ["suspend", "edit", "resume"])
                self.assertFalse(app._pending_waits)

        asyncio.run(drive())

    def test_footer_keeps_help_visible_and_routes_safe_mouse_shortcuts(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.jump import JumpScreen
        from nyxuri.tui.screens import KeymapScreen
        from nyxuri.tui.widgets import ToastFooter

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(44, 14)) as pilot:
                ws = app.screen
                footer = ws.query_one(ToastFooter)
                hint = footer.query_one("#footer-hint")
                self.assertIn("ctrl+p", str(hint.content))
                await pilot.click("#footer-hint")
                self.assertIsInstance(app.screen, JumpScreen)
                await pilot.press("escape")
                footer.show_toast("ok", "快照" * 10, duration=0)
                await pilot.pause()
                self.assertEqual(str(hint.content), "?")
                self.assertLessEqual(hint.region.right, 44)
                # Pilot bounds clicks by the padded screen's content width.
                await pilot.resize_terminal(104, 14)
                await pilot.pause()
                self.assertEqual(hint.size.width, len(str(hint.content)))
                self.assertTrue(await pilot.click("#footer-hint", offset=(hint.size.width - 1, 0)))
                await pilot.pause()
                self.assertIsInstance(app.screen, KeymapScreen)
                await pilot.press("escape")
                footer.clear_toast()
                self.assertIn("ctrl+p", str(hint.content))

        asyncio.run(drive())

    def test_diagnostics_share_audit_and_route_to_flagged_plugin(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane
        from nyxuri.tui.workshop import PluginsPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(80, 24)) as pilot:
                ws = app.screen
                await app.workers.wait_for_complete()
                pane = ws.query_one(SystemPane)
                plugins = ws.query_one(PluginsPane)
                ws.switch_to("plugins", sub="repos")
                ws.switch_to("system", sub="doctor")
                await pilot.pause()
                self.assertEqual(pane._doc_rows[0][1], "niri")
                self.audit.assert_called_once_with()
                self.audit.return_value = {"kitty": "Ghost"}
                with patch("nyxuri.deploy.repos.refresh_repo") as remote:
                    await pilot.press("r")
                    await app.workers.wait_for_complete()
                    self.assertEqual(pane._doc_rows[0][1], "kitty")
                    remote.assert_not_called()
                await pilot.press("d")
                self.assertEqual((ws.active_tab, plugins._selected_uid()), ("plugins", "kitty"))
                self.audit.side_effect = OSError("unreadable")
                ws.switch_to("system", sub="doctor")
                await pilot.press("r")
                await app.workers.wait_for_complete()
                self.assertEqual(pane._doc_rows, [])
                self.assertTrue(pane.query_one("#sys-view-doctor").has_class("is-empty"))
                self.assertIn("failed", str(pane.query_one("#sys-doc-empty").content))

        asyncio.run(drive())

    def test_snapshot_filter_preserves_path_across_resize_refresh_and_actions(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        entries = [self.env.home / f"snapshot_2026040{i}_103000" for i in (1, 2, 3)]
        for path, note in zip(entries, ("Text", "Before fonts", "After fonts")):
            path.mkdir()
            (path / "note.txt").write_text(note, encoding="utf8")

        async def drive():
            app = NyxuriApp()
            with patch("nyxuri.host.backup.get_all_backups", return_value=entries) as scan:
                async with app.run_test(size=(104, 34)) as pilot:
                    pane = app.screen.query_one(SystemPane)
                    scan.assert_not_called()
                    app.screen.switch_to("system", sub="snap")
                    await app.workers.wait_for_complete()
                    self.assertEqual(pane._selected_snap(), entries[-1])
                    await pilot.press("slash", *"0402", "space", *"font", "enter")
                    self.assertEqual(pane._snap_visible, [entries[1]])
                    self.assertEqual(pane._selected_snap(), entries[1])
                    await pilot.resize_terminal(56, 30)
                    await pilot.press("escape")
                    self.assertEqual(pane._selected_snap(), entries[1])
                    scan.assert_called_once_with()
                    with (
                        patch.object(pane, "_do_snap_delete") as delete,
                        patch.object(pane, "_do_snap_rollback") as rollback,
                    ):
                        await pilot.press("x")
                        await app.workers.wait_for_complete()
                        delete.assert_called_once_with(str(entries[1]))
                        await pilot.press("r")
                        await app.workers.wait_for_complete()
                        rollback.assert_called_once_with(str(entries[1]), None, "2026-04-02 10:30  Before fonts")
                        await pilot.press("slash", *"zz", "enter")
                        self.assertIsNone(pane._selected_snap())
                        self.assertEqual(app.screen.focused.id, "sys-snap-input")
                        pane.snap_delete()
                        self.assertEqual(delete.call_count, 1)
                    await pilot.press("escape", "R")
                    await app.workers.wait_for_complete()
                    self.assertEqual(scan.call_count, 2)

        asyncio.run(drive())

    def test_pkg_source_query_coalesces_and_does_not_steal_focus(self):
        from nyxuri.system import pkg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        release = threading.Event()

        def capture(_function, query):
            if query == "repo old":
                release.wait(5)
                return 0, ["[PAC] old"], []
            return 0, ["[AUR] kitty-tools", "[AUR] kitty", "[AUR] -bad", "[AUR] bad name", "oops"], []

        async def drive():
            app = NyxuriApp()
            with patch("nyxuri.tui.flows.core._captured", side_effect=capture) as read:
                async with app.run_test(size=(80, 24)) as pilot:
                    ws = app.screen
                    pane = ws.query_one(SystemPane)
                    ws.switch_to("system", sub="pkg")
                    pane._search_pkgs("repo old")
                    pane._search_pkgs("aur discarded")
                    pane._search_pkgs("aur kitty")
                    ws.switch_to("overview")
                    release.set()
                    await app.workers.wait_for_complete()
                    self.assertEqual(read.call_args_list, [call(pkg.search, "repo old"), call(pkg.search, "aur kitty")])
                    self.assertEqual(ws.focused.id, "overview-list")
                    self.assertEqual(pane._pkg_search_hits, [("aur", "kitty"), ("aur", "kitty-tools")])
                    ws.switch_to("system", sub="pkg")
                    with patch("nyxuri.system.pkg.preferred_manager", return_value="paru"), \
                            patch.object(pane.session, "confirm", return_value=0) as confirm, \
                            patch("nyxuri.system.pkg.install") as install:
                        pane.pkg_activate()
                        await app.workers.wait_for_complete()
                        self.assertIn("kitty", confirm.call_args.args[0][0])
                        self.assertEqual(confirm.call_args.kwargs["default"], 0)
                        install.assert_not_called()

        asyncio.run(drive())

    def test_keymap_scrolls_and_ctrl_c_leaves_app(self):
        from nyxuri.tui.app import CANCEL, NyxuriApp
        from nyxuri.tui.screens import KeymapScreen

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(44, 12)) as pilot:
                app.screen.switch_to("plugins", sub="repos")
                await pilot.press("question_mark")
                self.assertIsInstance(app.screen, KeymapScreen)
                box = app.screen.query_one("#box")
                self.assertLessEqual(box.region.bottom, 12)
                await pilot.press("pagedown")
                await pilot.pause(0.25)
                self.assertGreater(box.scroll_y, 0)
                await pilot.press("ctrl+c")
            self.assertEqual(app.return_value, CANCEL)

        asyncio.run(drive())

    def test_long_profile_plan_opens_at_the_top_with_cancel_visible(self):
        from nyxuri.system.i18n import msg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.screens import ConfirmScreen

        async def drive():
            app = NyxuriApp(
                initial_screen_factory=lambda: ConfirmScreen(
                    [msg("tui_profile_confirm", 12)],
                    [msg("tui_choice_cancel"), msg("tui_profile_apply")],
                    0, context=[f"Plugin {i}" for i in range(12)],
                )
            )
            async with app.run_test(size=(44, 14)) as pilot:
                box = app.screen.query_one("#box")
                plan = box.query_one("#confirm-context")
                actions = box.query_one("#confirm-actions")
                self.assertEqual(plan.scroll_y, 0)
                self.assertGreater(plan.size.height, 0)
                self.assertLessEqual(actions.region.bottom, box.content_region.bottom)
                self.assertLessEqual(actions.region.bottom, 14)
                self.assertLessEqual(app.screen.query_one(".hint").region.bottom, 14)
                await pilot.press("pagedown")
                self.assertGreater(plan.scroll_y, 0)
                await pilot.press("right")
                self.assertEqual(app.screen.selected, 1)
                await pilot.press("left")
                await pilot.press("enter")
            self.assertEqual(app.return_value, 0)

        asyncio.run(drive())
