"""Execute the real QML configuration helpers with local JavaScript fixtures."""

import json
import shutil
import subprocess
import unittest

from tests.utils import SHELL_DIR, TempEnv


def _module(alias: str, path: str, exports: str) -> str:
    text = (SHELL_DIR / path).read_text(encoding="utf-8")
    body = "\n".join(
        line for line in text.splitlines()
        if not line.strip().startswith((".pragma", ".import "))
    )
    return f"const {alias} = (() => {{\n{body}\nreturn {{ {exports} }};\n}})();\n"


def run_config_js(case: unittest.TestCase, script: str, *, toml: bool = False):
    """Bundle QML file imports for Node without depending on a live Shell."""
    if not shutil.which("node"):
        case.skipTest("node required for JS engine tests")
    code = (
        _module("Engine", "services/config/ConfigLayerEngine.js",
                "isPlainObject, deepEqual, deepMerge, diffAgainstBase, buildLayeredConfig, "
                "getAtPath, setAtPath, deleteAtPath, changedTopSections")
        + _module("Schema", "services/config/ConfigSchema.js", "buildDefaults, normalizeTree, normalizeLeaf")
        + _module("SidebarPolicy", "commons/SidebarPolicy.js", "configTargets, normalizeSide, roles")
        + _module("Languages", "commons/i18n/Languages.js",
                  "SOURCE_LANGUAGE, normalizeLanguage, preferredLanguage, translationLanguages")
        + _module("Defs", "services/config/SchemaDefs.js", "SCHEMA")
    )
    if toml:
        code += _module("Toml", "commons/Toml.js", "parse, stringify")
    # Use stdin because the schema exceeds Windows' command-line length limit.
    with TempEnv() as env:
        result = subprocess.run(
            ["node", "-"], input=code + script, capture_output=True, text=True,
            encoding="utf-8", cwd=env.home, timeout=20,
        )
    case.assertEqual(result.args, ["node", "-"])
    case.assertEqual(result.returncode, 0, result.stdout + result.stderr)
    return json.loads(result.stdout)
