"""Shared offline catalogue, including the exact package names used by both UIs."""

import json
import unittest

from nyxuri.system.app_catalog import CATEGORIES, load_catalog
from tests.utils import TempEnv


class AppCatalogTest(unittest.TestCase):
    def setUp(self):
        self.path = self.enterContext(TempEnv()).home / "apps.json"
        self.apps = {item["id"]: item for item in load_catalog()}

    def test_curated_apps_have_bilingual_search_terms_and_verified_ids(self):
        dual = [app for app in self.apps.values() if app["arch"] and app["winget"]]
        self.assertGreaterEqual(len(dual), 48)
        self.assertEqual({app["category"] for app in dual}, set(CATEGORIES))
        for app in self.apps.values():
            with self.subTest(app=app["id"]):
                self.assertRegex(app["zh"], r"[\u4e00-\u9fff]")
                self.assertRegex(app["en"], r"[A-Za-z]")
                self.assertRegex(app["tags"][0], r"[\u4e00-\u9fff]")
                self.assertRegex(app["tags"][1], r"[A-Za-z]")
        for slug, arch, winget in (
            ("firefox", "firefox", "Mozilla.Firefox"),
            ("blender", "blender", "BlenderFoundation.Blender"),
            ("vscode", "", "Microsoft.VisualStudioCode"),
            ("code-oss", "code", ""),
        ):
            self.assertEqual((self.apps[slug]["arch"], self.apps[slug]["winget"]), (arch, winget))

    def test_rejects_unsafe_or_ambiguous_catalog_entries(self):
        base = self.apps["firefox"]
        for change in (
            {"arch": "-Syu"}, {"arch": "extra/firefox"}, {"arch": "a b"},
            {"winget": "--source"}, {"winget": "Mozilla.Firefox;start"},
            {"arch": "", "winget": ""}, {"id": "../app"}, {"category": "custom"},
            {"tags": []}, {"tags": ["one"]}, {"tags": "firefox"}, {"name": "bad\nname"}, {"zh": None},
            {"website": "http://example.org/"}, {"website": "file:///tmp/app"},
            {"website": "https://example.org@other.net"}, {"website": "https://example.org:bad"},
            {"website": "https://example.org\\evil"}, {"command": "ignored"},
        ):
            with self.subTest(change=change):
                self.path.write_text(json.dumps([base | change]), encoding="utf-8")
                with self.assertRaises(ValueError):
                    load_catalog(self.path)

    def test_rejects_duplicate_identifiers_and_keys(self):
        base = self.apps["firefox"]
        for key in ("id", "arch", "winget"):
            with self.subTest(key=key):
                other = self.apps["blender"] | {key: base[key].lower()}
                self.path.write_text(json.dumps([base, other]), encoding="utf-8")
                with self.assertRaises(ValueError):
                    load_catalog(self.path)
        self.path.write_text('[{"id":"duplicate",' + json.dumps(base)[1:] + "]", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            load_catalog(self.path)
