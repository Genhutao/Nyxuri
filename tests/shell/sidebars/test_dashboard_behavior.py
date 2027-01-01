"""Dashboard navigation, stale-message safety, calendar and weather lifetimes."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import unittest

from tests.shell.sidebars.test_sidebars_m3 import DASHBOARD, QML_RUNNER, SHELL, _fn_source, _setup_mock_qs_tree
from tests.utils import TempEnv


INBOX = DASHBOARD / "notifications"
WEATHER = DASHBOARD / "weather"
TOOLS = DASHBOARD / "infotools"


@unittest.skipUnless(shutil.which("node"), "node is needed for the dashboard JS contracts")
class DashboardBehaviorTest(unittest.TestCase):
    def execute(self, source: str, *, timezone: str = "UTC") -> None:
        with TempEnv() as env:
            result = subprocess.run(
                ["node", "-"],
                input="const assert = require('node:assert/strict');\n" + source,
                text=True,
                encoding="utf-8",
                capture_output=True,
                timeout=30,
                cwd=env.home,
                env={**os.environ, "TZ": timezone},
            )
        self.assertEqual(result.args, ["node", "-"])
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_live_tab_handoff_and_retirement(self):
        dashboard = DASHBOARD / "DashboardSidebar.qml"
        methods = "\n".join(_fn_source(dashboard, name) for name in ("commitView", "ink", "retains"))
        self.execute(methods + """
const root = {contentRetained: true, activeView: "info", requestedView: "tools", retiringView: "", retains};
const viewHost = {mix: 1};
assert.deepEqual([ink("info"), ink("tools"), ink("weather")], [1, 0, 0]);
viewHost.mix = 0;
commitView();
assert.equal(root.activeView, "tools");
assert.deepEqual([ink("info"), ink("tools"), ink("weather")], [1, 0, 0]);
root.requestedView = "weather";
for (const t of [0.12, 0.38, 0.77, 1]) {
    viewHost.mix = t;
    assert.deepEqual([ink("info"), ink("tools"), ink("weather")], [1 - t, t, 0]);
}
assert(!retains("info"));
commitView();
assert.deepEqual([ink("info"), ink("tools"), ink("weather")], [0, 0, 1]);
viewHost.mix = 0.32;
root.requestedView = "info";
commitView();
assert(retains("weather"));
root.contentRetained = false;
assert(!retains("weather"));
""")

    def test_visible_notifications_preserve_identity_and_recent_limit(self):
        self.execute((INBOX / "InboxNavigation.js").read_text(encoding="utf-8") + """
const history = Array.from({length: 500}, (_, i) => ({notificationId: i}));
const messages = visibleMessages(history, true);
assert.equal(messages.length, 20);
assert.equal(messages.at(-1).notificationId, 480);
assert.deepEqual(visibleMessages(history, false), [history[499], history[498]]);
assert.equal(history[0].notificationId, 0);
assert.equal(selectedIndex([], 4, 0), -1);
assert.equal(selectedIndex(messages, 496, 1), 3);
messages.unshift({notificationId: 500});
assert.equal(selectedIndex(messages, 496, 3), 4);
messages.splice(4, 1);
assert.equal(selectedIndex(messages, 496, 4), 4);
assert.equal(selectedIndex(messages, -1, 20), 19);
assert.equal(selectedIndex(messages, -1, -1), 0);
""")

    def test_keyboard_scrolling_accounts_for_nonzero_list_origins(self):
        self.execute((INBOX / "InboxNavigation.js").read_text(encoding="utf-8") + """
for (const origin of [-360, 0, 28]) {
    for (const viewport of [96, 320, 680]) {
        for (let y = origin; y < origin + 1200; y += 17) {
            for (const requested of [origin, origin + 80, origin + 360]) {
                const next = revealOffset(origin, requested, viewport, 1240, y, 40);
                assert.ok(next >= origin);
                assert.ok(next <= origin + 1240 - viewport);
                assert.ok(next <= y && next + viewport >= y + 40);
                assert.equal(revealOffset(origin, next, viewport, 1240, y, 40), next);
            }
        }
    }
}
assert.equal(revealOffset(0, 200, 240, 1240, 330, 440), 330);
assert.equal(revealOffset(-48, 20, 540, 80, 0, 20), -48);
""")

    def test_swipe_uses_only_the_original_message_ids(self):
        dismiss = _fn_source(INBOX / "NotificationGroup.qml", "destroyWithAnimation")
        self.execute(dismiss + """
const root = {notifications: [{notificationId: 17}, {notificationId: 19}]};
const background = {anchors: {leftMargin: 0}};
const dragManager = {resetDrag() {}};
const destroyAnimation = {running: false};
destroyWithAnimation(true);
root.notifications.push({notificationId: 20});
destroyWithAnimation(false);
assert.deepEqual(destroyAnimation.ids, [17, 19]);
assert.equal(destroyAnimation.left, true);
""")

    def test_calendar_local_dates_across_dst_and_leap_days(self):
        self.execute((TOOLS / "CalendarLayout.js").read_text(encoding="utf-8") + """
const date = (year, month, day) => new Date(year, month - 1, day, 12);
const parts = d => [d.getFullYear(), d.getMonth() + 1, d.getDate(), d.getHours()];
assert.deepEqual(parts(shiftMonth(date(2024, 1, 31), 1)), [2024, 2, 29, 12]);
assert.deepEqual(parts(shiftMonth(date(2025, 3, 31), -1)), [2025, 2, 28, 12]);
assert.deepEqual(parts(shiftMonth(date(2024, 12, 31), 1)), [2025, 1, 31, 12]);
assert.deepEqual(parts(shiftDay(date(2024, 3, 9), 1)), [2024, 3, 10, 12]);
assert.deepEqual(parts(shiftDay(date(2024, 11, 3), -1)), [2024, 11, 2, 12]);
for (const year of [2024, 2025, 2026]) {
    for (let month = 1; month <= 12; month++) {
        const today = date(year, month, 14);
        const cells = getCalendarLayout(today, true, today).flat();
        assert.equal(cells.length, 42);
        assert.equal(cells[0].date.getDay(), 1);
        assert.equal(cells[41].date.getDay(), 0);
        assert.equal(cells.filter(c => c.today === 1).length, 1);
        assert.deepEqual(parts(cells.find(c => c.today === 1).date), parts(today));
        for (let i = 1; i < cells.length; i++)
            assert.deepEqual(parts(cells[i].date), parts(shiftDay(cells[i-1].date, 1)));
    }
}
""", timezone="America/New_York")

    def test_weather_leases_release_on_hide_and_reacquire_on_reopen(self):
        weather = WEATHER / "WeatherView.qml"
        self.execute(_fn_source(weather, "releaseWeather") + "\n" + _fn_source(weather, "syncWeatherLease") + """
let weatherLeaseId = "";
let id = 0;
const events = [];
const WeatherService = {
    allocateLeaseId(prefix) { return prefix + ":" + (++id); },
    acquire(value) { events.push("+" + value); },
    release(value) { events.push("-" + value); },
};
const root = {leaseRequested: false, releaseWeather};
for (const active of [false, true, true, false, false, true]) {
    root.leaseRequested = active;
    syncWeatherLease();
}
releaseWeather();
releaseWeather();
assert.equal(weatherLeaseId, "");
assert.deepEqual(events, ["+weather-view:1", "-weather-view:1", "+weather-view:2", "-weather-view:2"]);
""")

    def test_forecast_reserves_exact_metric_height_before_loading(self):
        layout = _fn_source(WEATHER / "WeatherViewMath.js", "detailsLayout")
        self.execute(layout + """
for (const gap of [14, 17.5, 38]) {
    for (const minCard of [160, 174, 216]) {
        for (let width = 232; width <= 582; width++) {
            const {columns, card, height} = detailsLayout(width, minCard, gap);
            assert.equal(columns, width >= 2*minCard+10 ? 2 : 1);
            assert.ok(card >= minCard);
            assert.equal(columns*card + (columns-1)*10, width);
            const lastRow = Math.floor(8 / columns);
            assert.equal(lastRow*(card + gap) + card, height);
        }
    }
}
""")

    def test_default_action_is_scoped_to_one_message(self):
        open_selected = _fn_source(INBOX / "NotificationGroup.qml", "openSelected")
        self.execute(open_selected + """
const events = [];
const root = {expanded: false, multipleNotifications: true,
    selectedMessage: {notificationId: 19, hasAction: true},
    toggleExpanded() { this.expanded = !this.expanded; events.push("toggle"); }};
const NotificationService = {
    defaultAction(message) { return message.hasAction; },
    invokeDefaultAction(id) { events.push(id); },
};
openSelected();
openSelected();
root.selectedMessage.hasAction = false;
openSelected();
root.selectedMessage = null;
openSelected();
assert.deepEqual(events, ["toggle", 19, "toggle"]);
""")

    def test_lap_table_uses_chronological_totals_and_deltas(self):
        stopwatch = TOOLS / "Stopwatch.qml"
        functions = "\n".join(_fn_source(stopwatch, name) for name in ("mainTime", "centiseconds", "formatTime", "lapText"))
        self.execute(functions + r"""
const root = { mainTime, centiseconds, formatTime };
assert.equal(lapText([]), "");
assert.equal(lapText([213, 8209, 10122]),
    "1\t00:02.13\t00:02.13\n2\t01:22.09\t01:19.96\n3\t01:41.22\t00:19.13");
assert.equal(formatTime(720000), "120:00.00");
""")

    def test_day_and_night_actions_use_sky_ink_in_each_scene(self):
        view = (WEATHER / "WeatherView.qml").read_text(encoding="utf-8")
        header = (WEATHER / "WeatherHeader.qml").read_text(encoding="utf-8")
        self.assertIn("color: action.enabled ? root.headerInk : root.headerInkMuted", header)
        self.assertIn("surfaceColor: root.headerBackdrop", header)
        palette = (WEATHER / "WeatherSceneMath.js").read_text(encoding="utf-8").replace(".pragma library", "")
        colors = re.findall(r"property color (dayInk|nightInk): Qt\.rgba\(([^)]+)\)", view)
        self.assertEqual(len(colors), 2)
        swatches = "\n".join(f"const {name} = [{rgba}].slice(0,3);" for name, rgba in colors)
        self.execute(palette + "\n" + swatches + """
function luminance(rgb) {
    const c = rgb.map(channel => channel <= 0.04045 ? channel/12.92 : ((channel+0.055)/1.055)**2.4);
    return 0.2126*c[0] + 0.7152*c[1] + 0.0722*c[2];
}
for (const scene of ["clear", "partly", "overcast", "rain", "storm", "snow", "fog"]) {
    for (const night of [false, true]) {
        const sky = scenePalette(scene, false, night).top.match(/[a-f0-9]{2}/gi).map(s => parseInt(s,16)/255);
        const ink = luminance(night ? nightInk : dayInk);
        const background = luminance(sky);
        const contrast = (Math.max(ink,background)+0.05)/(Math.min(ink,background)+0.05);
        assert.ok(contrast >= 3, [scene,night,contrast].join(" "));
    }
}
""")


def make_dashboard_probe(home):
    imports = _setup_mock_qs_tree(home)
    commons = imports / "qs" / "commons"
    services = imports / "qs" / "services"
    dashboard = imports / "qs" / "plugins" / "sidebars" / "dashboard"
    for relative in ("DashboardSidebarContent.qml", "weather/WeatherHeader.qml",
                     "infotools/CalendarWidget.qml", "infotools/CalendarLayout.js"):
        target = dashboard / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(DASHBOARD / relative, target)
    for name in ("SidebarPolicy.js", "DateFormat.js"):
        shutil.copyfile(SHELL / "commons" / name, commons / name)
    mocks = {
        "WidgetState": """
            property string view: "info"
            function sidebarView(role) { return view; }
            function setSidebarView(role, name) { view = name; }""",
        "WeatherService": "property bool hasValidData: true\nproperty real currentTemperatureC: 20",
        "UiPreferences": "function weatherTemperature(c) {return c * 1.8 + 32;}",
        "I18nService": 'property string language: "en"',
        "TimeService": "property double now: Date.now()",
    }
    with (services / "qmldir").open("a", encoding="utf-8") as module:
        for name, body in mocks.items():
            module.write(f"singleton {name} 1.0 {name}.qml\n")
            (services / f"{name}.qml").write_text(
                "pragma Singleton\nimport QtQuick\nQtObject {\n" + body + "\n}\n", encoding="utf-8")
    qs = imports / "Quickshell"
    qs.mkdir()
    (qs / "qmldir").write_text("module Quickshell\nsingleton Quickshell 1.0 Clipboard.qml\n", encoding="utf-8")
    (qs / "Clipboard.qml").write_text(
        'pragma Singleton\nimport QtQuick\nQtObject {property string clipboardText: ""}', encoding="utf-8")
    probe = dashboard / "probe.qml"
    probe.write_text("""
import QtQuick
import qs.services
import "./weather"
import "./infotools"
Item {
    width: 304
    height: 512
    property int edits: 0
    DashboardSidebarContent {
        id: tabs
        width: parent.width
        foreground: true
        bodyFocusTarget: calendar
    }
    WeatherHeader {
        id: header
        width: parent.width
        y: tabs.height
        headerInk: "#122232"
        headerBackdrop: "#88ffffff"
        headerInkMuted: headerInk
        headerErrorInk: headerInk
        onEditRequested: edits++
    }
    CalendarWidget {
        id: calendar
        y: header.y + header.height
        width: parent.width
        compact: true
    }
    Component.onCompleted: Qt.callLater(() => {
        if (tabs.currentIndex !== 0 || tabs.passiveTempLabel !== " 68°") return Qt.exit(1);
        tabs.selectTab(-1, true);
        if (WidgetState.view !== "weather" || tabs.currentIndex !== 2) return Qt.exit(2);
        tabs.foreground = false;
        tabs.selectTab(0, true);
        if (WidgetState.view !== "weather") return Qt.exit(3);
        header.firstFocusItem.click();
        if (edits !== 1) return Qt.exit(4);
        calendar.selectedDate = new Date(2024, 0, 31, 12);
        calendar.changeMonth(1);
        if (calendar.dateKey !== "2024-02-29") return Qt.exit(5);
        Qt.exit(0);
    })
}
""", encoding="utf-8")
    return imports, probe


class DashboardQmlTest(unittest.TestCase):
    @unittest.skipUnless(QML_RUNNER.is_file(), "Qt 6 QML runner unavailable")
    def test_tabs_header_and_calendar_offscreen(self):
        with TempEnv() as env:
            imports, probe = make_dashboard_probe(env.home)
            result = subprocess.run(
                [str(QML_RUNNER), str(probe)],
                cwd=env.home,
                env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QML_IMPORT_PATH": str(imports),
                     "QML2_IMPORT_PATH": str(imports), "QT_QUICK_BACKEND": "software"},
                text=True, capture_output=True, timeout=30,
            )
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 0, output)
        for diagnostic in ("ReferenceError", "Binding loop detected", "TypeError", "Cannot assign"):
            self.assertNotIn(diagnostic, output)
