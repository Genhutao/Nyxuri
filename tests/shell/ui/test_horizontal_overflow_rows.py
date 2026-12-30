import os
import shutil
import subprocess
import unittest

from tests.shell.sidebars.test_sidebars_m3 import _setup_mock_qs_tree
from tests.shell.ui.test_m3e_controls import QML_RUNNER
from tests.utils import SHELL_DIR, TempEnv

UI = SHELL_DIR / "ui"
CLIPBOARD = SHELL_DIR / "plugins" / "clipboard"
SERVICES = SHELL_DIR / "services"


def read(path):
    return path.read_text(encoding="utf-8")


def block(source, marker):
    start = source.index("{", source.index(marker))
    depth = 0
    for end in range(start, len(source)):
        if source[end] == "{":
            depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0:
                return source[start:end + 1]
    raise ValueError("unclosed block: " + marker)


def make_software_probe(home):
    imports = _setup_mock_qs_tree(home)
    ui = imports / "qs" / "ui"
    with (ui / "qmldir").open("a", encoding="utf-8") as module:
        for name in ("HorizontalFadeFlickable", "StyledFlickable", "WheelScrollController"):
            shutil.copyfile(UI / f"{name}.qml", ui / f"{name}.qml")
            module.write(f"{name} 1.0 {name}.qml\n")
        module.write("StyledScrollBar 1.0 StyledScrollBar.qml\n")
    (ui / "StyledScrollBar.qml").write_text("import QtQuick.Controls\nScrollBar {}\n", encoding="utf-8")
    shutil.copyfile(CLIPBOARD / "ClipboardCategoryBar.qml", home / "ClipboardCategoryBar.qml")
    probe = home / "probe.qml"
    probe.write_text("""import QtQuick
import qs.ui.m3 as M3

Window {
    width: 260
    height: 120
    visible: true
    ClipboardCategoryBar {
        id: strip
        width: 220
        categories: categoryDefinitions()
    }
    M3.Elevation { id: shadow; width: 80; height: 24; level: 3 }
    Timer {
        property int step: 0
        interval: 40
        running: true
        repeat: true
        onTriggered: {
            if (strip.GraphicsInfo.api !== GraphicsInfo.Software || !strip.overflows) return Qt.exit(1);
            if (!strip.clip || strip.layer.enabled || strip.leftFadeOpacity !== 1 || strip.rightFadeOpacity !== 1)
                return Qt.exit(2);
            if (shadow.children.some(child => child.item)) return Qt.exit(3);
            if (step === 0) {
                strip.activeCategory = "file";
            } else if (step === 1) {
                if (strip.contentX < strip.contentWidth - strip.width - 1) return Qt.exit(4);
                strip.activeCategory = "all";
            } else {
                return Qt.exit(strip.contentX === 0 ? 0 : 5);
            }
            step++;
        }
    }
}
""", encoding="utf-8")
    return imports, probe


class HorizontalFadeFlickableTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_software_keeps_overflowing_categories_visible_and_reveals_selection(self):
        with TempEnv() as env:
            imports, probe = make_software_probe(env.home)
            cmd = [str(QML_RUNNER), "-I", str(imports), str(probe)]
            result = subprocess.run(
                cmd, cwd=env.home, capture_output=True, text=True, timeout=20,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
                     "QT_QUICK_CONTROLS_STYLE": "Basic"},
            )
            self.assertEqual(result.args, cmd)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for diagnostic in ("ReferenceError", "TypeError", "Binding loop", "Cannot assign"):
            self.assertNotIn(diagnostic, output)

    def test_shared_horizontal_flickable_fades_both_edges_only_when_overflowing(self):
        source = read(UI / "HorizontalFadeFlickable.qml")
        self.assertIn("import QtQuick.Effects", source)
        self.assertIn("StyledFlickable {", source)
        self.assertIn("property real fadeWidth: 24", source)
        self.assertIn("readonly property bool horizontalOverflow: contentWidth > width + 0.5", source)
        self.assertIn("if (width <= 0 || !horizontalOverflow)", source)
        self.assertIn("function fadeShouldBeActive(isStart: bool): bool", source)
        self.assertIn("function revealItem(item, margin)", source)
        self.assertIn("flickableDirection: Flickable.HorizontalFlick", source)
        self.assertIn("showVerticalScrollBar: false", source)
        self.assertIn("horizontalOverflow && fadeWidth > 0 && GraphicsInfo.api !== GraphicsInfo.Software", source)
        self.assertIn("layer.enabled: root._canFade && (root.leftFadeOpacity < 1 || root.rightFadeOpacity < 1)", source)
        self.assertIn("layer.enabled: root.layer.enabled", block(source, "layer.effect: MultiEffect"))
        self.assertIn("layer.effect: MultiEffect {", source)
        self.assertIn("maskEnabled: true", source)
        self.assertIn("maskSource: mask", source)
        self.assertIn("orientation: Gradient.Horizontal", source)
        self.assertIn("position: root.fadeFraction", source)
        self.assertIn("position: 1 - root.fadeFraction", source)
        self.assertIn("color: Qt.rgba(0, 0, 0, root.leftFadeOpacity)", source)
        self.assertIn("color: Qt.rgba(0, 0, 0, root.rightFadeOpacity)", source)
        self.assertIn("item.mapToItem(root.contentItem, 0, 0)", source)
        self.assertIn("Behavior on leftFadeOpacity", source)
        self.assertIn("Behavior on rightFadeOpacity", source)


class ClipboardCategoryBarOverflowTest(unittest.TestCase):
    def test_category_bar_uses_fade_flickable_with_safe_padding_and_keyboard_reveal(self):
        source = read(CLIPBOARD / "ClipboardCategoryBar.qml")
        self.assertIn("HorizontalFadeFlickable {", source)
        self.assertIn("readonly property bool overflows: width > 0 && categoryGroup.implicitWidth > width + 0.5", source)
        self.assertIn("readonly property real edgePadding: overflows ? fadeWidth : 0", source)
        self.assertIn("fadeWidth: 20", source)
        self.assertIn("contentWidth: categoryGroup.implicitWidth + edgePadding * 2", source)
        self.assertIn("x: root.edgePadding", source)
        self.assertIn("boundsBehavior: Flickable.StopAtBounds", source)
        self.assertIn("onActiveCategoryChanged: Qt.callLater(root.revealActive)", source)
        self.assertIn("Component.onCompleted: Qt.callLater(root.revealActive)", source)
        self.assertIn("function revealActive()", source)
        self.assertIn("root.categories.findIndex(", source)
        self.assertIn("root.revealItem(categoryGroup.segmentItemAt(index), root.fadeWidth)", source)
        self.assertIn("M3.ButtonGroup {", source)
        self.assertIn("onItemClicked: index => root.categorySelected(root.categories[index].value)", source)
        self.assertIn("signal categorySelected(string value)", source)
        self.assertIn("function categoryDefinitions()", source)
        self.assertEqual(source.count('value: "'), 8)
        group = read(UI / "m3" / "ButtonGroup.qml")
        segment = block(group, "function segmentItemAt(index)")
        self.assertIn("!Number.isInteger(index) || index < 0 || index >= count", segment)
        self.assertIn("return null;", segment)
        self.assertIn("root.useModel ? modelRepeater.itemAt(index) : root._customKids[index]", segment)

    def test_shared_button_group_exposes_segments_and_accessible_names(self):
        source = read(UI / "legacy" / "StyledButtonGroup.qml")
        self.assertIn("function segmentItemAt(index)", source)
        self.assertIn("return segmentRepeater.itemAt(index);", source)
        self.assertIn("id: segmentRepeater", source)
        self.assertIn("Accessible.role: Accessible.Button", source)
        self.assertIn("Accessible.name: segment.labelText", source)
        self.assertIn("Accessible.description: segment.tooltipText", source)
        self.assertIn("onClicked: root.valueSelected(segment.segmentValue, segment.modelData)", source)
        self.assertIn("hoverEnabled: true", source)


class NotificationActionRowOverflowTest(unittest.TestCase):
    def test_action_row_uses_fade_flickable_and_reveals_focused_actions(self):
        source = read(SERVICES / "NotificationContent.qml")
        self.assertIn("readonly property bool actionOverflows: actionFlick.width > 0 && actionRow.implicitWidth > actionFlick.width + 0.5", source)
        self.assertIn("HorizontalFadeFlickable {", source)
        self.assertIn("id: actionFlick", source)
        self.assertIn("fadeWidth: M3Tokens.dp(20)", source)
        self.assertIn("property real edgePadding: delegateRoot.actionOverflows ? fadeWidth : 0", source)
        self.assertIn("contentWidth: actionRow.implicitWidth + edgePadding * 2", source)
        self.assertIn("x: actionFlick.edgePadding", source)
        self.assertIn("onActiveFocusChanged:", source)
        self.assertIn("actionFlick.revealItem(actionButton, actionFlick.fadeWidth)", source)
        self.assertIn("flickableDirection: Flickable.HorizontalFlick", source)
        self.assertIn("boundsBehavior: Flickable.StopAtBounds", source)
        self.assertIn("accessibleName: actionButton.modelData.text", source)
        self.assertIn("onClicked: root.manager.invokeAction(actionButton.modelData)", source)
        self.assertIn("root.manager.invokeDefaultAction(delegateRoot.modelData.notificationId)", source)
        self.assertIn("root.manager.dismissPopup(delegateRoot.modelData.notificationId)", source)
        self.assertIn("StyledListView {", source)
        self.assertIn("sanitizedBody()", source)
        self.assertNotIn("contentWidth: actionRow.implicitWidth\n", source)


if __name__ == "__main__":
    unittest.main()
