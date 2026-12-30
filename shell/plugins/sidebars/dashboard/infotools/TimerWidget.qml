pragma ComponentBehavior: Bound

import QtQuick
import qs.services

// Pure QtQuick M3 Expressive Timer view & keyboard shortcut host.
// Mode selection (Pomodoro | Stopwatch) is owned by ToolsPane's Secondary Tabs.
Item {
    id: root

    property bool shortcutsEnabled: false
    property bool presentationActive: true
    property bool tabFocused: false
    property int currentTab: 0

    signal tabChangeRequested(int tabIndex)

    focus: true

    function toggleCurrentTimer() {
        if (root.currentTab === 0)
            TimerService.togglePomodoro();
        else
            TimerService.toggleStopwatch();
    }

    function resetCurrentTimer() {
        if (root.currentTab === 0)
            TimerService.resetPomodoro();
        else
            TimerService.stopwatchReset();
    }

    Shortcut {
        enabled: root.shortcutsEnabled && (root.activeFocus || root.tabFocused)
        sequence: "Space"
        context: Qt.WindowShortcut
        autoRepeat: false
        onActivated: root.toggleCurrentTimer()
    }

    Shortcut {
        enabled: root.shortcutsEnabled
        sequence: "S"
        context: Qt.WindowShortcut
        autoRepeat: false
        onActivated: root.toggleCurrentTimer()
    }

    Shortcut {
        enabled: root.shortcutsEnabled
        sequence: "R"
        context: Qt.WindowShortcut
        autoRepeat: false
        onActivated: root.resetCurrentTimer()
    }

    Shortcut {
        enabled: root.shortcutsEnabled && root.currentTab === 1
        sequence: "L"
        context: Qt.WindowShortcut
        autoRepeat: false
        onActivated: TimerService.stopwatchRecordLap()
    }

    Shortcut {
        enabled: root.shortcutsEnabled
        sequence: "PgDown"
        context: Qt.WindowShortcut
        autoRepeat: false
        onActivated: root.tabChangeRequested(1)
    }

    Shortcut {
        enabled: root.shortcutsEnabled
        sequence: "PgUp"
        context: Qt.WindowShortcut
        autoRepeat: false
        onActivated: root.tabChangeRequested(0)
    }

    Loader {
        anchors.fill: parent
        active: root.presentationActive
        source: root.currentTab === 0 ? "PomodoroTimer.qml" : "Stopwatch.qml"
    }
}
