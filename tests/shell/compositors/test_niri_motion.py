"""Stock Niri motion overlays, isolated from the user's compositor and config."""
import shutil
import subprocess
import unittest
from unittest.mock import call, patch

from nyxuri.deploy import forms, profiles
from nyxuri.deploy.atomic import atomic_replace_item
from nyxuri.deploy.manifest import load_manifest_for
from shell.scripts.system.vendor import kdl
from tests.utils import TempEnv


class NiriMotionTest(unittest.TestCase):
    def setUp(self):
        env = self.enterContext(TempEnv()).env
        self.src = env.plugins_src / "niri"
        self.motion = self.src / "__forms__" / "motion"
        self.dest = env.config_dir / "niri"
        self.overlay = self.dest / "nyxuri-motion.kdl"
        self.reload = self.enterContext(patch.object(forms, "timed_run"))

    def test_motion_is_an_optional_overlay_before_user_rules(self):
        slot = forms.list_slots("niri")["motion"]
        self.assertEqual(set(slot["variants"]), {"default", "spatial", "off"})
        self.assertEqual(forms.get_active_slot("niri", "motion"), "default")
        self.assertEqual(slot["target"], self.overlay.name)
        self.assertIn(self.overlay.name, load_manifest_for("niri").preserve)
        base = self.src / self.overlay.name
        self.assertEqual(base.read_bytes(), (self.motion / "default.kdl").read_bytes())
        self.assertFalse(kdl.parse(base.read_text(encoding="utf-8")).nodes)
        config = kdl.parse((self.src / "config.kdl").read_text(encoding="utf-8"))
        includes = [node for node in config.nodes if node.name == "include"]
        names = [node.args[0] for node in includes]
        index = names.index(self.overlay.name)
        self.assertEqual(names.count(self.overlay.name), 1)
        self.assertIs(includes[index].props.get("optional"), True)
        self.assertLess(names.index("animations.kdl"), index)
        self.assertLess(index, names.index("__custom__.kdl"))

    def test_swap_replay_and_disable_leave_personal_animations_intact(self):
        self.assertTrue(atomic_replace_item(self.src, self.dest))
        base = self.dest / "animations.kdl"
        custom = self.dest / "__custom__.kdl"
        base.write_bytes(b'animations { window-open { duration-ms 171; }; }\r\n')
        custom.write_bytes(b'// personal\r\nanimations { screenshot-ui-open { off; }; }\r\n')

        def other_files():
            return {p.name: p.read_bytes() for p in self.dest.glob("*.kdl") if p != self.overlay}

        before = other_files()
        # Only the state write and compositor IPC are mocked. Exercise the real
        # slot resolver and atomic file replacement even on Windows without flock.
        state = self.enterContext(patch.object(forms, "set_form_slot"))
        self.assertTrue(forms.use_form("niri", "motion", "spatial"))
        active = (self.motion / "spatial.kdl").read_bytes()
        self.assertEqual(self.overlay.read_bytes(), active)
        self.assertEqual(other_files(), before)
        state.assert_called_once_with("niri", "motion", "spatial")
        self.overlay.write_text("// outdated\n", encoding="utf-8")
        with patch.object(forms, "get_form_slots", return_value={"motion": "spatial"}) as lookup:
            self.assertEqual(forms.replay_active_forms("niri", load_manifest_for("niri")), [])
        lookup.assert_called_once_with("niri")
        self.assertEqual(self.overlay.read_bytes(), active)
        self.assertFalse(forms.use_form("niri", "motion", "not-a-preset"))
        self.assertEqual(self.overlay.read_bytes(), active)
        self.assertTrue(forms.use_form("niri", "motion", "off"))
        off = kdl.parse(self.overlay.read_text(encoding="utf-8")).nodes
        self.assertEqual([node.name for node in off], ["animations"])
        self.assertEqual([node.name for node in off[0].nodes], ["off"])
        self.assertTrue(forms.use_form("niri", "motion", "default"))
        self.assertEqual(self.overlay.read_bytes(), (self.motion / "default.kdl").read_bytes())
        self.assertEqual(other_files(), before)
        self.assertEqual(state.call_args_list, [
            call("niri", "motion", name) for name in ("spatial", "off", "default")
        ])
        self.assertEqual(self.reload.call_args_list, 4 * [
            call(["niri", "msg", "action", "load-config-file"], 5,
                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        ])

    def test_studio_can_request_motion_without_adopting_a_local_overlay(self):
        plugin = next(item for item in profiles.studio_catalog() if item["id"] == "niri")
        self.assertIn("spatial", plugin["slots"]["motion"]["variants"])
        data = {"schemaVersion": 1, "plugins": [{"id": "niri", "slots": {"motion": "spatial"}}]}
        self.assertEqual(profiles.plan(data)["items"][0]["slots"], {"motion": "spatial"})
        self.dest.mkdir()
        local = b"// personal settings\n"
        self.overlay.write_bytes(local)
        with self.assertRaises(ValueError):
            profiles.plan(data)
        self.assertEqual(self.overlay.read_bytes(), local)
        self.reload.assert_not_called()

    def test_only_window_events_use_the_stock_shader_interface(self):
        nodes = kdl.parse((self.motion / "spatial.kdl").read_text(encoding="utf-8")).nodes
        self.assertEqual([node.name for node in nodes], ["animations"])
        events = {node.name: node.nodes for node in nodes[0].nodes}
        hooks = {name: setting.args[0] for name, settings in events.items()
                 for setting in settings if setting.name == "custom-shader"}
        self.assertEqual(set(hooks), {"window-open", "window-close", "window-resize"})
        for event, source in hooks.items():
            self.assertIn("vec4 " + event.removeprefix("window-") + "_color(", source)
            self.assertIn("niri_clamped_progress", source)
            self.assertNotIn("uniform ", source)
        for event in ("workspace-switch", "window-movement", "horizontal-view-movement"):
            self.assertEqual([node.name for node in events[event]], ["spring"])
        self.assertEqual(events["window-movement"][0].props, events["horizontal-view-movement"][0].props)
        self.assertEqual(events["window-resize"][0].props, events["window-movement"][0].props)

    @unittest.skipUnless(shutil.which("niri"), "stock niri not installed")
    def test_stock_niri_accepts_all_three_overlays(self):
        self.assertTrue(atomic_replace_item(self.src, self.dest))
        for name in ("default", "spatial", "off"):
            with self.subTest(name=name):
                self.assertTrue(atomic_replace_item(self.motion / (name + ".kdl"), self.overlay))
                config = self.dest / "config.kdl"
                result = subprocess.run(["niri", "validate", "-c", str(config)], cwd=self.dest,
                                        capture_output=True, text=True, timeout=15)
                self.assertEqual(result.args, ["niri", "validate", "-c", str(config)])
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
