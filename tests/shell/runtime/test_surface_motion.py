"""Launcher arrival, four-edge Dock feedback and focus ordering in isolation."""

from __future__ import annotations

import os
from pathlib import Path
import shutil
import subprocess
import unittest

from tests.shell.runtime.test_launcher_lifecycle import function
from tests.shell.ui.test_m3e_controls import COMMONS_FILES, QML_RUNNER, _write_qmldir
from tests.utils import SHELL_DIR, TempEnv

DOCK = SHELL_DIR / "plugins/dock"


def surface_probe(home: Path) -> tuple[Path, Path]:
    tree = home / "imports"
    q = tree / "Quickshell"
    q.mkdir(parents=True)
    for name, component in {
        "Singleton": "QtObject {}",
        "Edges": "QtObject { enum Side { Top, Left, Bottom, Right } }",
        "Region": "QtObject { property Item item }",
        "PopupAnchor": """QtObject {
            property var window
            property Item item
            property int gravity
            property int edges
        }""",
        "PopupWindow": """Item {
            property color color
            property var mask
            property PopupAnchor anchor: PopupAnchor {}
        }""",
    }.items():
        (q / f"{name}.qml").write_text("import QtQuick\n" + component, encoding="utf-8")
    _write_qmldir(q, "Quickshell", list(q.glob("*.qml")))

    for branch, names in (
        ("commons", COMMONS_FILES + ("Resources.qml",)),
        ("services", ("ApplicationIcon.qml",)),
        ("ui", ("MaterialSymbol.qml", "StyledFlickable.qml", "StyledScrollBar.qml",
                "WheelScrollController.qml", "ThemeIcon.qml", "PopupToolTip.qml")),
        ("ui/m3", ("ColorAnim.qml", "EffectsAnim.qml", "SpatialAnim.qml", "Elevation.qml",
                   "Label.qml", "Surface.qml", "StateLayer.qml", "FocusIndicator.qml", "RevealContainer.qml")),
        ("commons/i18n", ()),
    ):
        dest = tree / "qs" / branch
        dest.mkdir(parents=True, exist_ok=True)
        for name in names:
            shutil.copyfile(SHELL_DIR / branch / name, dest / name)
        if branch == "commons/i18n":
            (dest / "I18n.qml").write_text(
                "pragma Singleton\nimport QtQuick\nQtObject { function tr(t) { return t; } }\n",
                encoding="utf-8",
            )
        if branch == "ui":
            tooltip = dest / "PopupToolTip.qml"
            tooltip.write_text(tooltip.read_text(encoding="utf-8").replace(
                "root.QsWindow.window", "root.Window.window"), encoding="utf-8")
            (dest / "CompositorBlurRegion.qml").write_text(
                """import QtQuick
QtObject { property var targetWindow; property Item backgroundItem; property bool blurEnabled }
""", encoding="utf-8",
            )
        if branch == "services":
            (dest / "ApplicationService.qml").write_text(
                """pragma Singleton
import QtQuick
QtObject {
    function findById(id) {
        return id === "org.nyxuri.Settings" ? {id, icon:"", symbol:"settings"} : null;
    }
    function iconSource(path) { return String(path); }
}
""", encoding="utf-8",
            )
            (dest / "IconThemeService.qml").write_text(
                """pragma Singleton
import QtQuick
QtObject {
    property var available: ({})
    function resolveFileIcons(names) { return names.map(n => available[n]).filter(Boolean); }
}
""", encoding="utf-8",
            )
        _write_qmldir(dest, "qs." + branch.replace("/", "."), list(dest.glob("*.qml")))

    for name in ("DockAppButton.qml", "DockButton.qml", "DockIconMotion.qml", "DockMenuView.qml", "DockWindowMarks.qml"):
        shutil.copyfile(DOCK / name, home / name)
    shutil.copyfile(SHELL_DIR / "plugins/launcher/views/ResultArrival.qml", home / "ResultArrival.qml")
    (home / "DockService.qml").write_text(
        """pragma Singleton
import QtQuick
QtObject {
    property string position: "bottom"
    property string style: "float"
    property int renderedIconSize: 64
    property int slotSize: 76
    property int dockHeight: 82
    property int focusedWindowId: -1
    property var toplevelsByKey: ({})
    function pendingFor(key) { return false; }
    function desktopActions(id) { return [{id:"edit",name:"Edit",icon:"image://icon/missing"}]; }
}
""",
        encoding="utf-8",
    )
    (home / "qmldir").write_text("singleton DockService 1.0 DockService.qml\n", encoding="utf-8")
    probe = home / "Surfaces.qml"
    probe.write_text(PROBE, encoding="utf-8")
    return tree, probe


PROBE = r"""import QtQuick
import QtTest
import Quickshell
import qs.commons
import qs.services
import "."

Window {
    id: win
    width: 760
    height: 500
    visible: true
    property bool backingWindowVisible: true
    property bool naturalFinish: false
    property var pendingIcon: null
    property int closes: 0
    property int activated: 0
    TestEvent { id: hand }

    DockAppButton {
        id: button
        x: 460
        y: 30
        appToplevel: ({key:"app:org.nyxuri.Settings", desktopId:"org.nyxuri.Settings", name:"Settings", icon:"", symbol:""})
        slotPitch: 80
        proximity: 1
    }
    DockMenuView {
        id: appMenu
        x: 420
        y: 170
        maxHeight: 280
        maxWidth: 240
        model: button.buildContextMenuModel()
    }

    ResultArrival {
        id: arrival
        route: ""
        query: ""
        hasResults: false
    }
    DockIconMotion {
        id: icon
        width: 64
        height: 64
        slotPitch: 80
        floating: true
        hovered: true
        pressed: false
        dragging: false
        edge: "bottom"
        proximity: 1
    }
    DockWindowMarks {
        id: marks
        width: 46
        height: 46
        edge: icon.edge
        panel: true
        appIsActive: true
        windowCount: 8
        focusedWindowIndex: 7
        smartIndicator: true
        showAllDots: true
        pending: false
    }
    DockMenuView {
        id: menu
        x: 100
        maxHeight: 110
        maxWidth: 224
        model: [
            {type:"separator"},
            {text:"A <b>window</b>", action: () => ++win.activated, closeAction: () => ++win.closes},
            {text:"Unavailable", enabled:false},
            {type:"separator"},
            {text:"A long name that must stay inside the presentation area", action: () => ++win.activated}
        ]
    }

    function find(item, name, value) {
        if (!item || !item.visible)
            return null;
        if (name in item && (value === undefined || item[name] === value))
            return item;
        for (const child of item.children ?? []) {
            const result = find(child, name, value);
            if (result) return result;
        }
        return null;
    }

    function checkDock() {
        const app = find(button, "applicationId", "org.nyxuri.Settings");
        if (!app || app.resolvedSource || app.hasArtwork || !find(app, "text", "settings")) return 25;
        if (!find(appMenu, "text", "settings") || !find(appMenu, "text", "apps")) return 26;
        hand.mouseMove(button, button.width / 2, button.height / 2, 0, Qt.NoButton, Qt.NoModifier);
        const tip = find(button, "contextualEdge");
        if (!tip?.popupWindow || !button.buttonHovered || tip.popupWindow.anchor.item !== button) return 27;
        for (const [edge, side] of [["top", Edges.Bottom], ["bottom", Edges.Top], ["left", Edges.Right], ["right", Edges.Left]]) {
            button.dockPosition = edge;
            const anchor = tip.popupWindow.anchor;
            if (tip.contextualEdge !== edge || anchor.edges !== side || anchor.gravity !== side) return 28;
            const box = app.mapToItem(button, 0, 0, app.width, app.height);
            const excess = edge === "top" ? box.y + box.height - button.height : edge === "bottom" ? -box.y
                : edge === "left" ? box.x + box.width - button.width : -box.x;
            const gap = button.vertical ? tip.horizontalMargin : tip.verticalMargin;
            if (excess <= 0 || gap < excess + 1) return 29;
            button.proximity = 0;
            if (gap !== (button.vertical ? tip.horizontalMargin : tip.verticalMargin)) return 30;
            button.proximity = 1;
        }
        Appearance.reducedMotion = true;
        if (tip.horizontalMargin !== tip.horizontalPadding || tip.verticalMargin !== tip.verticalPadding) return 31;
        Appearance.reducedMotion = false;
        button.enabled = false;
        if (tip.popupWindow || tip.visible) return 32;
        button.appToplevel = {key:"app:Missing", desktopId:"Missing", name:"Missing",
            icon:"image://icon/Missing?fallback=application-x-executable"};
        if (app.resolvedSource || !find(app, "text", "apps") || find(app, "text", "settings")) return 33;
        win.pendingIcon = app;
        IconThemeService.available = {"Missing":"data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="};
        return 0;
    }

    function check() {
        Appearance.detailMotion = "expressive";
        arrival.route = "apps";
        if (arrival.running) return 1;
        arrival.hasResults = true;
        if (!arrival.running || arrival.offset(0) >= 0 || arrival.offset(3) >= arrival.offset(0)) return 2;
        arrival.query = "a";
        if (arrival.running || arrival.offset(2) !== 0) return 3;
        arrival.hasResults = false;
        arrival.query = "ab";
        arrival.hasResults = true;
        if (arrival.running) return 4;
        arrival.fromBottom = true;
        arrival.route = "files";
        if (!arrival.running || arrival.offset(1) <= 0) return 5;
        arrival.visible = false;
        arrival.visible = true;
        if (arrival.running || arrival.offset(2) !== 0) return 6;
        arrival.route = "wallpapers";
        if (!arrival.running) return 7;
        Appearance.reducedMotion = true;
        if (arrival.running || arrival.offset(0) !== 0 || icon.scale !== 1) return 8;
        Appearance.reducedMotion = false;
        if (arrival.running || icon.gain <= 0) return 9;
        Appearance.travelScale = 1.5;
        const dockResult = win.checkDock();
        if (dockResult) return dockResult;
        icon.proximity = 0.84375;
        if (icon.width * icon.scale >= icon.slotPitch) return 10;
        for (const edge of ["top", "bottom", "left", "right"]) {
            icon.edge = edge;
            const vertical = edge === "left" || edge === "right";
            const near = edge === "top" || edge === "left";
            const origin = edge === "top" ? Item.Top : edge === "bottom" ? Item.Bottom : edge === "left" ? Item.Left : Item.Right;
            if (icon.transformOrigin !== origin || marks.vertical !== vertical) return 11;
            if ((vertical ? marks.centerX : marks.centerY) !== (near ? marks.inset : 46 - marks.inset)) return 12;
            if (marks.count !== 5 || marks.marked !== 4) return 13;
        }
        marks.smartIndicator = false;
        if (marks.expanded * marks.count > marks.usable) return 14;
        marks.appIsActive = false;
        marks.showAllDots = false;
        if (marks.count !== 1 || marks.marked !== -1) return 15;
        marks.windowCount = 0;
        marks.pending = true;
        if (marks.count !== 1 || !marks.waiting) return 16;
        Appearance.detailMotion = "off";
        arrival.route = "commands";
        if (arrival.running || icon.scale !== 1) return 17;
        if (menu.width > 224 || menu.height !== 110) return 18;
        menu.moveFocus(1, true);
        if (menu.currentIndex !== 1) return 19;
        menu.moveFocus(1, false);
        if (menu.currentIndex !== 4 || !win.activeFocusItem?.accessibleName?.startsWith("A long")) return 20;
        menu.moveFocus(1, false);
        if (menu.currentIndex !== 1 || win.activeFocusItem?.accessibleName !== "A <b>window</b>") return 21;
        menu.activate(menu.model[1], false);
        menu.activate(menu.model[1], true);
        if (win.activated !== 1 || win.closes !== 1) return 22;
        Appearance.detailMotion = "subtle";
        arrival.route = "apps";
        if (!arrival.running) return 23;
        win.naturalFinish = true;
        return 0;
    }

    Timer {
        running: true
        interval: 30
        onTriggered: {
            const result = win.check();
            if (result)
                Qt.exit(result);
        }
    }
    Timer {
        running: win.naturalFinish && !arrival.running && !!win.pendingIcon?.hasArtwork
        interval: 1
        onTriggered: {
            if (arrival.offset(3) !== 0 || arrival._last !== 0) return Qt.exit(24);
            const app = find(button, "applicationId", "Missing");
            if (!app?.hasArtwork || find(app, "text", "apps")) return Qt.exit(34);
            IconThemeService.available = {};
            if (app.hasArtwork || !find(app, "text", "apps")) return Qt.exit(35);
            Qt.exit(0);
        }
    }
    Timer { running: true; interval: 6000; onTriggered: Qt.exit(99) }
}
"""


class SurfaceMotionTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 runner unavailable")
    def test_arrival_four_edges_icons_tooltips_and_keyboard_menu(self):
        with TempEnv() as env:
            tree, probe = surface_probe(env.home)
            args = [str(QML_RUNNER), "-I", str(tree), str(probe)]
            result = subprocess.run(
                args, env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software"},
                cwd=env.home, timeout=15, text=True, capture_output=True,
            )
            self.assertEqual(result.args, [str(QML_RUNNER), "-I", str(tree), str(probe)])
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for message in ("ReferenceError", "Binding loop", "TypeError", "Cannot assign", "Unable to assign"):
            self.assertNotIn(message, output)

    @unittest.skipUnless(shutil.which("node"), "Node required for Dock behavior")
    def test_dock_projects_icon_hints_separately_from_application_ids(self):
        service = (DOCK / "DockService.qml").read_text(encoding="utf-8")
        model = (DOCK / "DockModel.js").read_text(encoding="utf-8")
        script = "\n".join((
            function(service, "_appIconName"), function(service, "_appDisplayName"),
            function(service, "_buildItem"), function(model, "itemsEqual"), function(model, "desktopId"),
        )) + """
const assert = require("node:assert/strict");
const DockModel = {desktopId};
const root = {_appDisplayName, _appIconName};
const entry = {id:"org.nyxuri.Settings", icon:"", symbol:"settings"};
const settings = _buildItem("app:org.nyxuri.Settings", entry, [], true);
assert.equal(settings.icon, "");
assert.equal(settings.symbol, "settings");
assert.equal(itemsEqual([settings], [{...settings}]), true);
assert.equal(itemsEqual([settings], [{...settings, symbol:"tune"}]), false);
const path = "/not-an-icon.png";
const untrusted = _buildItem("window:2", null, [{appId:path}], false);
assert.equal(untrusted.desktopId, path);
assert.equal(untrusted.icon, "");
assert.equal(_appIconName(null, [{iconPath:"/actual-icon.png"}]), "/actual-icon.png");
assert.equal(_appIconName({icon:"application"}, [{iconPath:"/actual-icon.png"}]), "application");
"""
        with TempEnv() as env:
            result = subprocess.run(
                ["node", "-"], input=script, cwd=env.home, timeout=12, text=True,
                encoding="utf-8", capture_output=True,
            )
            self.assertEqual(result.args, ["node", "-"])
        self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(shutil.which("node"), "Node required for Dock behavior")
    def test_losing_input_cancels_popup_and_drag_without_committing(self):
        apps = (DOCK / "DockApps.qml").read_text(encoding="utf-8")
        handlers = "\n".join(function(apps, key) for key in (
            "cancelInteraction", "closeContextMenu", "_openPendingContextMenu", "unprime", "cancelDrag",
        ))
        script = handlers + """
const assert = require("node:assert/strict");
let dragActive = true, dragIndex = 1, dropTargetIndex = 2, dragKey = "editor";
let dragStartX, dragStartY, dragCurrentX, dragCurrentY;
let contextMenuPending = true, pendingContextMenuModel = [{}], contextMenuSourceButton = {};
const hold = {running: true, stop() { this.running = false; }};
const dockContextMenu = {active: true, requestOpen() { assert.fail("reopened stale popup"); }};
const root = {
    acceptsInput: false, pressTarget: {}, lastHoveredButton: {}, buttonHovered: true,
    unprime, cancelDrag, closeContextMenu,
    get dragActive() { return dragActive; },
    get contextMenuPending() { return contextMenuPending; }
};
cancelInteraction();
assert.equal(hold.running, false);
assert.equal(root.pressTarget, null);
assert.equal(root.buttonHovered, false);
assert.equal(root.lastHoveredButton, null);
assert.equal(dragActive, false);
assert.equal(dropTargetIndex, -1);
assert.equal(contextMenuPending, false);
assert.equal(contextMenuSourceButton, null);
assert.deepEqual(pendingContextMenuModel, []);
assert.equal(dockContextMenu.active, false);
root.acceptsInput = true;
_openPendingContextMenu(); // queued before the edge change
assert.equal(dockContextMenu.active, false);
"""
        with TempEnv() as env:
            result = subprocess.run(
                ["node", "-"], input=script, cwd=env.home, timeout=12, text=True,
                encoding="utf-8", capture_output=True,
            )
            self.assertEqual(result.args, ["node", "-"])
        self.assertEqual(result.returncode, 0, result.stderr)

    @unittest.skipUnless(shutil.which("node"), "Node required for Dock behavior")
    def test_mru_ring_with_slow_focus_events_and_launch_expiry(self):
        source = (DOCK / "DockModel.js").read_text(encoding="utf-8").removeprefix(".pragma library")
        script = source + """
const assert = require("node:assert/strict");
const recent = [{id: 30}, {id: 10}, {id: 20}];
const stable = cycleOrder(recent);
assert.deepEqual(stable.map(item => item.id), [10, 20, 30]);
assert.equal(recent[0].id, 30);
const pick = (focused, step=1, prev=null, now=100, key="app:x", order=stable) =>
    cycleTarget(key, order, focused, recent[0], step, prev, now);
assert.equal(pick(-1).id, 30);
assert.equal(pick(30).id, 10);
assert.equal(pick(10, -1).id, 30);
assert.equal(pick(10, 2).id, 30);
assert.equal(pick(30, -4).id, 20);
assert.equal(pick(10, 1, null, 100, "app:x", []), null);
const first = pick(10), second = pick(10, 1, first, 135);
assert.equal(first.id, 20);
assert.equal(second.id, 30);
assert.equal(pick(20, 1, second, 160).id, 10); // only first acknowledgement arrived
assert.equal(pick(10, 1, first, 700).id, 20); // stale
assert.equal(pick(10, 1, first, 99).id, 20); // clock went backwards
assert.equal(pick(10, 1, first, 170, "app:y").id, 20);
assert.equal(pick(99, 1, second, 170).id, 30); // another window took focus
assert.equal(pick(10, 1, first, 170, "app:x", [{id:10},{id:30}]).id, 30);
const pending = {a:{deadline:900,windowIds:["3"]}, b:{deadline:250,windowIds:[]}};
assert.equal(pendingDelay(pending, 200), 50);
assert.equal(pendingDelay({}, 100), 0);
assert.equal(pendingDelay(pending, 265), 1);
const survivors = pendingLaunches(pending, {a:{windows:[{id:3}]}}, 250);
assert.equal(pendingDelay(survivors, 250), 650);
assert.equal(pendingDelay(pendingLaunches(survivors, {a:{windows:[{id:3},{id:4}]}}, 300), 300), 0);
"""
        with TempEnv() as env:
            result = subprocess.run(
                ["node", "-"], input=script, cwd=env.home, timeout=12, text=True,
                encoding="utf-8", capture_output=True,
            )
            self.assertEqual(result.args, ["node", "-"])
        self.assertEqual(result.returncode, 0, result.stderr)
