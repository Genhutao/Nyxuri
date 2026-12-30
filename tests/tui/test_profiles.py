"""Profile UI routing and explicit, plan-bound confirmation."""

import asyncio
import os
import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch

from tests.utils import TempEnv


class TestProfileActions(unittest.TestCase):
    def setUp(self):
        from nyxuri.deploy import profiles
        from nyxuri.system import i18n
        from nyxuri.tui.flows.core import Session

        self.env = self.enterContext(TempEnv())
        self.enterContext(patch.dict(os.environ, USERPROFILE=str(self.env.home)))
        self.addCleanup(i18n.set_lang, i18n.get_lang())
        i18n.set_lang("en")
        self.path = self.env.home / profiles.PROFILE_FILENAME
        self.enterContext(patch("nyxuri.system.env.get_xdg_user_dir", return_value=self.env.home))
        self.api = self.enterContext(patch("nyxuri.deploy.profiles", create=True))
        self.plan = {"changes": 1, "items": [{"id": "kitty", "changed": True, "requires_root": True}]}
        self.api.plan.return_value = self.plan
        self.api.plan_lines.return_value = ["Enable kitty"]
        self.session = Session(app=object())
        self.session.loading = lambda _label, work: work()
        self.session.text = Mock(return_value=str(self.path))
        self.session.confirm = Mock(return_value=0)
        self.session.backend.ensure_sudo = Mock(return_value=True)
        self.session.run_task = Mock()

    def test_write_preserves_existing_file_and_cancel_never_writes(self):
        from nyxuri.tui.flows.profiles import profile_action

        s = self.session
        s.text.return_value = None
        self.assertEqual(profile_action(s, "studio", None), (None, False))
        self.assertEqual(s.text.call_args.kwargs["value"], str(self.env.home / "Nyxuri-Studio.html"))
        self.api.write_studio.assert_not_called()
        s.text.return_value = str(self.path)
        self.api.write_profile.side_effect = FileExistsError()
        self.assertEqual(profile_action(s, "export", None), (None, False))
        self.api.write_profile.assert_called_once_with(self.path, self.api.export_profile.return_value)
        self.assertIn("already exists", s.confirm.call_args.args[0][0])

    def test_preview_decline_and_unchanged_profiles_cannot_apply(self):
        from nyxuri.tui.flows.profiles import profile_action

        s = self.session
        self.assertEqual(profile_action(s, "plan", None), (self.path, False))
        self.assertEqual(len(s.confirm.call_args.args[1]), 1)
        self.assertEqual(profile_action(s, "apply", None), (self.path, False))
        self.assertEqual(s.confirm.call_args.kwargs["context"], ["Enable kitty"])
        self.assertEqual(s.confirm.call_args.kwargs["default"], 0)
        self.assertEqual(s.confirm.call_args.args[1][0].casefold(), "cancel")
        self.plan["changes"] = 0
        s.confirm.return_value = 1
        self.assertEqual(profile_action(s, "apply", None), (self.path, False))
        self.assertEqual(len(s.confirm.call_args.args[1]), 1)
        s.backend.ensure_sudo.assert_not_called()
        s.run_task.assert_not_called()
        self.api.apply.assert_not_called()

    def test_privilege_gate_and_execution_use_the_reviewed_plan(self):
        from nyxuri.host.plugin_packages import plugin_package_installer
        from nyxuri.tui.flows.profiles import profile_action

        s = self.session
        s.confirm.return_value = 1
        s.backend.ensure_sudo.return_value = False
        self.assertEqual(profile_action(s, "apply", None), (self.path, False))
        s.run_task.assert_not_called()
        s.backend.ensure_sudo.return_value = True
        task = Mock()
        s.run_task.side_effect = lambda _title, worker, **kwargs: worker(task)
        self.api.apply.return_value = [SimpleNamespace(plugin="kitty", detail="enabled", ok=True)]
        self.assertEqual(profile_action(s, "apply", None), (self.path, True))
        self.api.apply.assert_called_once_with(self.plan, install_packages=plugin_package_installer)
        task.post_step_finish.assert_called_once_with("profile", "ok")
        self.assertTrue(task.hold_open)

    def test_quick_jump_opens_studio_row_and_cancel_leaves_workspace_intact(self):
        from nyxuri.tui.app import NyxuriApp
        from nyxuri.tui.screens import TextPromptScreen
        from nyxuri.tui.system_pane import SystemPane

        async def drive():
            app = NyxuriApp()
            with (
                patch("nyxuri.state.store.is_onboarded", return_value=True),
                patch("nyxuri.deploy.engine.audit_plugins", return_value={}),
                patch("nyxuri.tui.flows.install.probe_overview_state", return_value={}),
            ):
                async with app.run_test(size=(80, 24)) as pilot:
                    ws = app.screen
                    await pilot.press("ctrl+p", *"studio", "enter")
                    pane = ws.query_one(SystemPane)
                    self.assertEqual(pane._active_sub, "profile")
                    self.assertEqual(ws.focused.id, "sys-profile-list")
                    self.assertEqual(ws.focused.highlighted, 0)
                    self.api.write_studio.assert_not_called()
                    await pilot.press("enter")
                    for _ in range(40):
                        if isinstance(app.screen, TextPromptScreen):
                            break
                        await pilot.pause(0.05)
                    self.assertIsInstance(app.screen, TextPromptScreen)
                    self.assertTrue(app.screen.value.endswith("Nyxuri-Studio.html"))
                    await pilot.press("escape")
                    await app.workers.wait_for_complete()
                    self.assertIs(app.screen, ws)
                    self.assertEqual(ws.focused.id, "sys-profile-list")
                    self.api.write_studio.assert_not_called()

        asyncio.run(drive())


class TestProfileRoundtrip(unittest.TestCase):
    def test_real_export_and_plan_preserve_file_and_stop_before_deployment(self):
        from nyxuri.deploy import profiles
        from nyxuri.tui.flows.profiles import profile_action

        with TempEnv() as env, patch("nyxuri.system.env.get_xdg_user_dir", return_value=env.home):
            path = env.home / profiles.PROFILE_FILENAME
            session = Mock()
            session.text.return_value = str(path)
            session.confirm.return_value = 0
            session.loading.side_effect = lambda _label, work: work()
            state = {"plugins": {"kitty": {"state": "enabled", "form": "transparent"}}}
            with patch("nyxuri.state.store.read_state", return_value=state):
                self.assertEqual(profile_action(session, "export", None), (path, False))
            data = profiles.load_profile(path)
            self.assertEqual(data["plugins"], [{"id": "kitty", "form": "transparent"}])
            self.assertEqual(profile_action(session, "export", None), (None, False))
            self.assertEqual(profiles.load_profile(path), data)
            with patch.object(profiles, "apply") as apply:
                self.assertEqual(profile_action(session, "apply", path), (path, False))
                self.assertIn("transparent", " ".join(session.confirm.call_args.kwargs["context"]))
                apply.assert_not_called()
