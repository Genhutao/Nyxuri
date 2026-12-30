"""Offline app discovery and explicit, package-bound confirmation."""

import asyncio
import os
from types import SimpleNamespace
import unittest
from unittest.mock import call, patch

from tests.utils import TempEnv


async def wait_until(pilot, predicate):
    async with asyncio.timeout(15):
        while not predicate():
            await pilot.pause(0.03)


class TestStore(unittest.TestCase):
    def setUp(self):
        from nyxuri.system import i18n

        env = self.enterContext(TempEnv())
        self.enterContext(patch.dict(os.environ, USERPROFILE=str(env.home)))
        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        self.enterContext(patch("nyxuri.state.store.is_onboarded", return_value=True))
        self.enterContext(patch("nyxuri.state.store.set_saved_lang"))
        self.enterContext(patch("nyxuri.state.store.all_plugins", return_value={}))
        self.enterContext(patch("nyxuri.state.store.active_shell", return_value="nyxuri-shell"))
        self.enterContext(patch("nyxuri.deploy.engine.audit_plugins", return_value={}))
        probe = {"theme": "dark", "shell": "nyxuri-shell", "shell_running": True}
        self.enterContext(patch("nyxuri.tui.flows.install.probe_overview_state", return_value=probe))
        self.inventory = SimpleNamespace(returncode=0, stdout="firefox\nkrita\n-bad\nbad name\n")
        self.read = self.enterContext(patch("nyxuri.system.pkg.run", return_value=self.inventory))
        self.install = self.enterContext(patch("nyxuri.system.pkg.install"))
        self.search = self.enterContext(patch("nyxuri.system.pkg.search_result"))

    def test_offline_index_supports_both_languages_and_exact_names(self):
        from nyxuri.system.width import display_width
        from nyxuri.tui.store import FeaturedApps

        store = FeaturedApps()
        self.assertTrue(all(item["arch"] for item in store.apps))
        self.assertNotIn("vscode", {item["id"] for item in store.apps})
        self.assertEqual(len(store.category_choices()), len(store.categories))
        for terms, expected in (
            ("ＲＥＮＤＥＲ 创意", "blender"),
            ("animation 建模", "blender"),
            ("火狐 containers", "firefox"),
            ("telegram-desktop", "telegram-desktop"),
            ("code", "code"),
        ):
            store.filter(terms)
            self.assertEqual(store.at(0)["arch"], expected)
        store.category = "media"
        store.filter("firefox")
        self.assertIsNone(store.at(0))
        store.filter("")
        self.assertTrue(all(item["category"] == "media" for item in store.visible))
        for width in (24, 37, 44, 58, 66):
            rows = store.rows(width, {"vlc"})
            self.assertTrue(all(display_width(row.plain) == width for row in rows))
        self.read.assert_not_called()
        self.search.assert_not_called()

    def test_shared_inventory_category_keyboard_mouse_and_language(self):
        from nyxuri.system import pkg
        from nyxuri.tui.app import CANCEL, NyxuriApp
        from nyxuri.tui.screens import ChooseScreen
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(80, 24)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                self.read.assert_not_called()
                ws.switch_to("system", sub="pkg")
                await app.workers.wait_for_complete()
                await pilot.press("tab")
                self.assertEqual(pane._pkg_mode, "featured")
                self.assertEqual(ws.focused.id, "sys-pkg-list")
                self.assertEqual(pane._pkg_installed_names, ["firefox", "krita"])
                self.assertIn("Installed", ws.focused._rows[0].plain)
                await pilot.press("slash", *"render", "enter")
                self.assertEqual(ws.focused.id, "sys-pkg-list")
                self.assertEqual(pane._current_pkg_target(), ("repo", "blender"))
                await pilot.press("L")
                self.assertIn("建模", pane.query_one("#sys-pkg-meta").content.plain)
                self.assertEqual(pane._featured.query, "render")
                await pilot.press("escape", "c")
                await wait_until(pilot, lambda: isinstance(app.screen, ChooseScreen))
                await pilot.press("down", "down", "enter")
                await app.workers.wait_for_complete()
                self.assertEqual(pane._featured.category, "creative")
                self.assertIn("创意", str(pane.query_one("#sys-pkg-category").content))
                self.assertTrue(await pilot.click("#pkg-tab-installed"))
                self.assertEqual(pane._pkg_visible_installed, ["firefox", "krita"])
                await pilot.press("v")
                self.assertEqual(pane._pkg_mode, "featured")
                self.assertEqual(pane._featured.category, "creative")
                self.assertTrue(await pilot.click("#sys-pkg-category"))
                await wait_until(pilot, lambda: isinstance(app.screen, ChooseScreen))
                await pilot.press("ctrl+c")
            self.assertEqual(app.return_value, CANCEL)

        asyncio.run(drive())
        self.read.assert_called_once_with(["pacman", "-Qq"], capture=True, timeout=pkg.QUERY_TIMEOUT)
        self.install.assert_not_called()
        self.search.assert_not_called()

    def test_featured_install_uses_pacman_only_after_confirmation(self):
        from nyxuri.system import pkg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.screens import ConfirmScreen
        from nyxuri.tui.system_pane import SystemPane

        def run(_session, _title, fn, *args, **kwargs):
            self.inventory.stdout += "blender\n"
            return fn(*args, **kwargs)

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(88, 26)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                ws.switch_to("system", sub="pkg")
                await app.workers.wait_for_complete()
                await pilot.press("tab", "enter")
                await wait_until(pilot, lambda: isinstance(app.screen, ConfirmScreen))
                self.assertEqual(len(app.screen.choices), 1)
                self.assertIn("https://www.firefox.com/", app.screen.body)
                await pilot.press("escape")
                await app.workers.wait_for_complete()
                await pilot.press("slash", *"blender", "enter", "i")
                await wait_until(pilot, lambda: isinstance(app.screen, ConfirmScreen))
                self.assertIn("https://www.blender.org/", app.screen.body)
                await pilot.press("escape")
                await app.workers.wait_for_complete()
                await pilot.press("enter")
                await wait_until(pilot, lambda: isinstance(app.screen, ConfirmScreen))
                self.assertEqual((app.screen.selected, app.screen.choices[0]), (0, "Cancel"))
                self.assertIn("blender from repo with pacman", app.screen.body[0])
                await pilot.press("enter")
                await app.workers.wait_for_complete()
                self.install.assert_not_called()
                await pilot.press("enter")
                await wait_until(pilot, lambda: isinstance(app.screen, ConfirmScreen))
                await pilot.press("right", "enter")
                await wait_until(pilot, lambda: "blender" in pane._pkg_installed_names)
                self.assertEqual(pane._current_pkg_target(), ("repo", "blender"))
                self.assertIn("Installed", ws.query_one("#sys-pkg-list")._rows[0].plain)

        self.install.return_value = True
        with patch("nyxuri.tui.flows.core.run_outcome_task", side_effect=run):
            asyncio.run(drive())
        self.install.assert_called_once_with(["blender"], source="repo", manager="pacman")
        self.assertEqual(self.read.call_args_list, [call(["pacman", "-Qq"], capture=True, timeout=pkg.QUERY_TIMEOUT)] * 2)
        self.search.assert_not_called()

    def test_missing_inventory_keeps_details_and_disables_install_until_retry(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(64, 20)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                self.inventory.returncode = 127
                ws.switch_to("system", sub="pkg")
                await app.workers.wait_for_complete()
                self.assertFalse(pane._pkg_loaded_installed)
                with patch.object(pane.session, "confirm", return_value=0) as confirm:
                    pane.pkg_activate()
                    await app.workers.wait_for_complete()
                    self.assertEqual(len(confirm.call_args.args[1]), 1)
                    self.assertIn("retry", " ".join(confirm.call_args.args[0]))
                self.inventory.returncode = 0
                await pilot.press("R")
                await app.workers.wait_for_complete()
                self.assertTrue(pane._pkg_loaded_installed)
                self.assertIn("firefox", pane._pkg_installed_names)

        asyncio.run(drive())
        self.install.assert_not_called()

    def test_missing_catalog_does_not_block_a_submitted_aur_query(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(80, 24)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                ws.switch_to("system", sub="pkg")
                # A missing catalogue skips the inventory worker. Wait for
                # Textual to lay out the newly visible tab before clicking it.
                await wait_until(pilot, lambda: pane.query_one("#pkg-tab-search").region.width > 0)
                self.assertTrue(pane.query_one("#sys-pkg-empty").display)
                self.read.assert_not_called()
                self.assertTrue(await pilot.click("#pkg-tab-search"))
                self.assertEqual(ws.focused.id, "sys-pkg-input")
                await pilot.press("a", "u", "r", "space", *"kitty")
                self.search.assert_not_called()
                await pilot.press("enter")
                await app.workers.wait_for_complete()
                self.assertEqual(pane._current_pkg_target(), ("aur", "kitty"))
                self.assertEqual(ws.focused.id, "sys-pkg-list")

        self.search.return_value = (0, ["[AUR] kitty"], [])
        with patch("nyxuri.tui.store.load_catalog", side_effect=OSError):
            asyncio.run(drive())
        self.search.assert_called_once_with("aur kitty")
        self.install.assert_not_called()

    def test_quick_jump_and_scoped_search_are_navigation_only(self):
        from nyxuri.system import pkg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(80, 24)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                await pilot.press("ctrl+p", *"ffmpeg")
                self.read.assert_not_called()
                self.assertEqual(app.screen.results[0].target.package, "ffmpeg")
                await pilot.press("enter")
                await app.workers.wait_for_complete()
                self.assertIs(app.screen, ws)
                self.assertEqual(ws.focused.id, "sys-pkg-list")
                self.assertEqual(pane._current_pkg_target(), ("repo", "ffmpeg"))
                await pilot.press("slash", *"repo", "space", *"kitty")
                self.assertIn("repo", str(pane.query_one("#sys-pkg-empty").content))
                self.search.assert_not_called()
                await pilot.press("enter")
                await app.workers.wait_for_complete()
                self.assertEqual(pane._pkg_mode, "search")
                self.assertEqual(pane._current_pkg_target(), ("repo", "kitty"))
                await pilot.press("ctrl+p", *"blender", "enter")
                self.assertIs(app.screen, ws)
                self.assertEqual(pane._pkg_mode, "featured")
                self.assertEqual(pane._current_pkg_target(), ("repo", "blender"))
                self.assertEqual(pane.query_one("#sys-pkg-input").value, "")

        self.search.return_value = (0, ["[PAC] kitty"], [])
        asyncio.run(drive())
        self.search.assert_called_once_with("repo kitty")
        self.install.assert_not_called()
        self.read.assert_called_once_with(["pacman", "-Qq"], capture=True, timeout=pkg.QUERY_TIMEOUT)

    def test_short_and_resized_terminals_keep_navigation_and_selection_in_view(self):
        from nyxuri.system.width import display_width
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(104, 34)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                ws.switch_to("system", sub="pkg")
                await app.workers.wait_for_complete()
                pane.focus_package("featured", "ffmpeg")
                await pilot.pause()
                for size in ((80, 24), (48, 16), (42, 12), (60, 20), (88, 26), (104, 34)):
                    with self.subTest(size=size):
                        await pilot.resize_terminal(*size)
                        await pilot.pause()
                        lst = pane.query_one("#sys-pkg-list")
                        nav = pane.query_one("#sys-nav")
                        self.assertEqual(pane._current_pkg_target(), ("repo", "ffmpeg"))
                        self.assertGreater(lst.size.height, 0)
                        self.assertLess(lst.highlighted - lst.scroll_y, lst.size.height)
                        self.assertLess(nav.highlighted - nav.scroll_y, nav.size.height)
                        self.assertEqual(lst.max_scroll_x, 0)
                        self.assertTrue(all(display_width(row.plain) <= lst.size.width - 2 for row in lst._rows))
                        self.assertLessEqual(pane.query_one("#sys-pkg-meta").region.bottom, lst.screen.size.height)
                        self.assertIn("ffmpeg", pane.query_one("#sys-pkg-meta").content.plain)

        asyncio.run(drive())
        self.install.assert_not_called()

    def test_unchanged_inventory_keeps_focus_and_reuses_mounted_rows(self):
        from nyxuri.system import pkg
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(80, 24)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                ws.switch_to("system", sub="pkg")
                await app.workers.wait_for_complete()
                await pilot.press("tab", "v")
                self.assertEqual(pane._pkg_mode, "search")
                self.assertEqual(ws.focused.id, "sys-nav")
                await pilot.press("v", "down")
                items = pane.query_one("#sys-pkg-list")
                self.assertIs(ws.focused, items)
                self.assertEqual(pane._current_pkg_target(), ("installed", "krita"))
                with patch.object(items, "set_items", wraps=items.set_items) as rebuild:
                    await pilot.press("R")
                    await app.workers.wait_for_complete()
                    rebuild.assert_not_called()
                    self.assertEqual(pane._current_pkg_target(), ("installed", "krita"))
                    self.assertIs(ws.focused, items)
                    self.inventory.stdout = "blender\nfirefox\nkrita\n"
                    await pilot.press("R")
                    await app.workers.wait_for_complete()
                    self.assertTrue(rebuild.called)
                    self.assertEqual(pane._current_pkg_target(), ("installed", "krita"))
                    self.assertEqual(items.highlighted, 2)

        asyncio.run(drive())
        self.assertEqual(self.read.call_args_list, [call(["pacman", "-Qq"], capture=True, timeout=pkg.QUERY_TIMEOUT)] * 3)
        self.install.assert_not_called()

    def test_small_terminal_shows_actions_after_a_long_website_or_status(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.screens import ConfirmScreen
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            async with app.run_test(size=(42, 12)) as pilot:
                ws = app.screen
                pane = ws.query_one(SystemPane)
                self.inventory.returncode = 127
                ws.switch_to("system", sub="pkg")
                await app.workers.wait_for_complete()
                pane.focus_package("featured", "fastfetch")
                await pilot.pause()
                for count in (1, 2):
                    if count == 2:
                        self.inventory.returncode = 0
                        await pilot.press("R")
                        await app.workers.wait_for_complete()
                    await pilot.press("enter")
                    await wait_until(pilot, lambda: isinstance(app.screen, ConfirmScreen))
                    await pilot.pause()
                    self.assertEqual(len(app.screen.choices), count)
                    self.assertEqual(app.screen.selected, 0)
                    choices = app.screen.query_one("#confirm-actions")
                    self.assertLessEqual(choices.region.bottom, app.screen.query_one("#box").content_region.bottom)
                    self.assertLessEqual(choices.region.bottom, app.size.height)
                    await pilot.press("escape")
                    await app.workers.wait_for_complete()

        asyncio.run(drive())
        self.install.assert_not_called()
