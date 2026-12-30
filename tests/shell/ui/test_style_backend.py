"""Exercise saved styles and reactive selection in a real Qt engine, offline."""

import json
import os
import shutil
import subprocess
import unittest
from pathlib import Path

from tests.shell.sidebars.test_sidebars_m3 import QML_RUNNER, _fn_source
from tests.utils import SHELL_DIR, TempEnv


def make_style_probe(home: Path) -> tuple[Path, Path]:
    imports = home / "imports"
    qs = imports / "qs"
    catalog = (SHELL_DIR / "commons/assets/style-presets.json").read_text(encoding="utf-8")
    first = json.loads(catalog)[0]
    for src in (
        "commons/SidebarPolicy.js", "commons/i18n/Languages.js", "commons/Toml.js",
        "services/config/SchemaDefs.js", "services/config/ConfigSchema.js",
        "plugins/settings/ThemeStyleBackend.qml", "plugins/settings/ThemeStyleValues.js",
    ):
        (qs / src).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(SHELL_DIR / src, qs / src)

    io = imports / "Quickshell/Io"
    io.mkdir(parents=True)
    (io / "qmldir").write_text("module Quickshell.Io\nFileView 1.0 FileView.qml\n", encoding="utf-8")
    (io / "FileView.qml").write_text("""import QtQuick
QtObject {
    property string path
    property bool watchChanges
    signal loaded()
    signal loadFailed()
    function text() { return %s; }
    Component.onCompleted: {
        if (path === "/fixture/commons/assets/style-presets.json" && !watchChanges) loaded();
        else loadFailed();
    }
}
""" % json.dumps(catalog), encoding="utf-8")

    props = []
    for key, value in first["effects"].items():
        prop_type = "bool" if type(value) is bool else "string" if isinstance(value, str) else "real"
        props.append(f"property {prop_type} {key}: {json.dumps(value)}")
    services = {
        "Paths": 'property string shareRoot: "/fixture"',
        "ConfigService": """
            property bool loading: false
            property bool promotePending: false
            property bool degraded: false
            property var userBase: ({effects: {shellFontScale: 1.24}})
            property var rows: []
            function getSection(path, fallback) {return path === "interfaceStyles.saved" ? rows : fallback;}
            function updateSection(path, data) {if (path === "interfaceStyles.saved") rows = data;}
        """,
        "ThemeService": """
            property var previousInterfaceStyle: null
            property int palettes: 0
            function setMatugenScheme(value) {
                ++palettes;
                PersonalizationConfig.setValue("matugenScheme", value);
            }
        """,
        "PersonalizationConfig": """
            id: root
            property bool ready: true
            property bool _hasUnpersistedPreview: false
            property int commits: 0
            property string matugenScheme: "scheme-content"
            function save() {++commits; _hasUnpersistedPreview = false;}
        """ + "\n".join(props) + "\n" + _fn_source(SHELL_DIR / "services/PersonalizationConfig.qml", "setValue"),
    }
    with (qs / "services/qmldir").open("w", encoding="utf-8") as module:
        module.write("module qs.services\n")
        for name, body in services.items():
            module.write(f"singleton {name} 1.0 {name}.qml\n")
            path = qs / f"services/{name}.qml"
            path.write_text("pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n", encoding="utf-8")

    probe = qs / "plugins/settings/Probe.qml"
    probe.write_text("""import QtQuick
import qs.services
Item {
    id: root
    ThemeStyleBackend { id: styles }
    function check() {
        if (styles.loadFailed || styles.presets.length !== 6 || styles.activePreset !== 0) return 1;
        if (styles.declared.effects.shellFontScale !== 1.24 || !styles.canRestore) return 2;
        const text = styles.styleToml();
        if (!text.startsWith("[theme]") || !text.includes("[effects]") || text.includes("shellReducedMotion")) return 16;
        ConfigService.degraded = true;
        if (styles.activate(styles.presets[3], false) || styles.saveCurrent("no")) return 3;
        ConfigService.degraded = false;
        ConfigService.promotePending = true;
        if (styles.editable) return 4;
        ConfigService.promotePending = false;
        if (!styles.activate(styles.presets[3], false) || styles.activePreset !== 3) return 5;
        if (PersonalizationConfig.commits !== 1 || ThemeService.palettes !== 1 || !styles.canUndo) return 6;
        PersonalizationConfig.shellFontScale = 1.08;
        if (styles.activePreset !== -1 || !styles.saveCurrent("  Custom  ")) return 7;
        if (styles.activeSaved !== 0 || styles.saveCurrent("CUSTOM") || styles.saved[0].name !== "Custom") return 8;
        const stale = styles.saved[0];
        if (!styles.activate(ThemeService.previousInterfaceStyle, true) || styles.canUndo) return 9;
        if (styles.activePreset !== 0 || styles.activeSaved !== -1) return 10;
        if (!styles.remove(stale) || !styles.saveCurrent("Custom") || styles.remove(stale)) return 11;
        if (styles.saved.length !== 1 || styles.saved[0].effects.shellFontScale !== 1) return 12;
        if (!styles.activate(styles.declared, false) || styles.canRestore || ThemeService.palettes !== 2) return 13;
        ConfigService.rows = [{name: "malformed"}];
        if (styles.libraryValid || styles.canSave || styles.remove(stale)) return 14;
        if (ConfigService.rows.length !== 1 || PersonalizationConfig.commits !== 3) return 15;
        return 0;
    }
    Timer { running: true; interval: 1; onTriggered: Qt.exit(root.check()) }
    Timer { running: true; interval: 5000; onTriggered: Qt.exit(99) }
}
""", encoding="utf-8")
    return imports, probe


class StyleBackendTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_reactive_library_and_session_undo(self):
        with TempEnv() as env:
            imports, probe = make_style_probe(env.home)
            result = subprocess.run(
                [str(QML_RUNNER), str(probe)], cwd=env.home, timeout=15, capture_output=True, text=True,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QML_IMPORT_PATH": str(imports), "QML2_IMPORT_PATH": str(imports)},
            )
            self.assertEqual(result.args, [str(QML_RUNNER), str(probe)])
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for message in ("ReferenceError", "Binding loop detected", "TypeError", "Cannot assign"):
            self.assertNotIn(message, output)
