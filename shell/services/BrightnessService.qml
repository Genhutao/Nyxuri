pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    signal brightnessChanged

    property var ddcMonitors: []
    property var pendingDdcMonitors: []
    property bool ddcRescanPending: false
    property var monitors: []
    readonly property string focusedScreenName: CompositorDriver.currentOutput
    readonly property var activeScreen: root.getScreenByName(root.focusedScreenName) || (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    readonly property var activeMonitor: root.getMonitorByName(root.focusedScreenName) || (root.monitors.length > 0 ? root.monitors[0] : null)
    readonly property var panel: root.monitors.find(m => root.isPanel(m.screenName)) || null
    readonly property bool available: !!root.activeMonitor?.available
    readonly property real brightnessValue: root.available ? root.activeMonitor.brightness : 0

    QtObject {
        id: backlightState

        property bool available: false
        property string deviceName: ""
        property int maxBrightness: 100
        property real brightness: 0

        signal changed

        function refresh() {
            if (!readProc.running)
                readProc.running = true;
        }

        readonly property Process readProc: Process {
            command: [Paths.systemScriptsDir + "/query-backlight.sh"]
            stdout: StdioCollector { id: backlightOutput }
            onExited: code => {
                const sample = code === 0 ? root.parseBacklight(backlightOutput.text) : null;
                backlightState.available = !!sample;
                if (sample) {
                    backlightState.deviceName = sample.device;
                    backlightState.maxBrightness = sample.max;
                    backlightState.brightness = sample.value;
                }
                // Keep watching the last device across transient read failures.
                backlightState.changed();
            }
        }
    }

    Component.onCompleted: {
        root.rebuildMonitors();
    }

    // B8.4: external brightnessctl keys write sysfs directly; without a watch
    // the service stays stale and the island's brightness OSD never fires.
    FileView {
        path: backlightState.deviceName.length > 0 ? "/sys/class/backlight/" + backlightState.deviceName + "/brightness" : ""
        watchChanges: true
        onFileChanged: backlightState.refresh()
    }

    Connections {
        target: Quickshell

        function onScreensChanged() {
            root.rebuildMonitors();
        }
    }

    function rebuildMonitors() {
        for (let i = 0; i < root.monitors.length; i += 1)
            root.monitors[i].destroy();

        const next = [];
        for (let i = 0; i < Quickshell.screens.length; i += 1)
            next.push(monitorComponent.createObject(root, {
                screen: Quickshell.screens[i]
            }));

        root.monitors = next;
        backlightState.refresh();
        root.rescanDdcMonitors();
    }

    Connections {
        target: backlightState
        function onChanged() {
            for (const monitor of root.monitors) {
                if (monitor.ready && !monitor.isDdc)
                    monitor.applyBacklight();
            }
        }
    }

    function backlightCommand(percent) {
        const command = ["brightnessctl", "--class", "backlight"];
        if (backlightState.deviceName.length > 0)
            command.push("--device", backlightState.deviceName);
        return command.concat(["s", percent + "%", "--quiet"]);
    }

    function sampleForRange(current, maximum) {
        if (!/^\d+$/.test(current) || !/^\d+$/.test(maximum))
            return null;
        const value = Number(current);
        const max = Number(maximum);
        if (max < 1 || max > 2147483647 || value > max)
            return null;
        return { value: value / max, max: max };
    }

    function parseBacklight(text) {
        const parts = String(text || "").trim().split(",");
        if (parts.length !== 5 || !parts[0] || parts[0].includes("/") || parts[1] !== "backlight")
            return null;
        const sample = root.sampleForRange(parts[2], parts[4]);
        if (sample)
            sample.device = parts[0];
        return sample;
    }

    function parseDdcBrightness(text) {
        const fields = String(text || "").trim().match(/^VCP\s+(?:0x)?10\s+C\s+(\d+)\s+(\d+)$/im);
        return fields ? root.sampleForRange(fields[1], fields[2]) : null;
    }

    function normalizeConnectorName(name) {
        const raw = String(name || "").trim();
        if (raw.length === 0)
            return "";
        return raw.replace(/^card[0-9]+-/, "");
    }

    function isPanel(name) {
        return /^(?:eDP|LVDS|DSI)(?:-|$)/i.test(root.normalizeConnectorName(name));
    }

    function getMonitorForScreen(screen) {
        if (!screen)
            return root.activeMonitor;
        return root.getMonitorByName(screen.name);
    }

    function getScreenByName(name) {
        const normalizedName = root.normalizeConnectorName(name);
        if (normalizedName.length === 0)
            return null;
        return Quickshell.screens.find(screen => root.normalizeConnectorName(screen.name) === normalizedName) || null;
    }

    function getMonitorByName(name) {
        const normalizedName = root.normalizeConnectorName(name);
        if (normalizedName.length === 0)
            return null;
        return root.monitors.find(m => root.normalizeConnectorName(m.screenName) === normalizedName) || null;
    }

    function setBrightness(val, allowZero) {
        root.setBrightnessForScreen(null, val, allowZero);
    }

    function setBrightnessForScreen(screen, val, allowZero) {
        const monitor = root.getMonitorForScreen(screen);
        if (monitor?.available)
            monitor.setBrightness(val, allowZero);
    }

    // Retry a failed read when the panel is opened, without polling in idle.
    function retryUnavailable(screen) {
        const monitor = root.getMonitorForScreen(screen);
        if (!monitor?.ready || monitor.available || monitor.reading)
            return;
        if (monitor.isDdc)
            monitor.refresh();
        else if (monitor.useBacklight)
            backlightState.refresh();
    }

    function rescanDdcMonitors() {
        ddcDetectProcess.settled = true;
        root.ddcRescanPending = false;
        pendingDdcMonitors = [];
        if (ddcDetectProcess.running) {
            root.ddcRescanPending = true;
            ddcDetectProcess.running = false;
            return;
        }
        root.startDdcDetection();
    }

    function startDdcDetection() {
        root.ddcRescanPending = false;
        pendingDdcMonitors = [];
        ddcDetectProcess.settled = false;
        ddcDetectProcess.running = true;
    }

    function parseDdcBlock(data) {
        const block = String(data || "").trim();
        if (!block.startsWith("Display "))
            return;

        const lines = block.split("\n").map(line => line.trim());
        const busLine = lines.find(line => line.startsWith("I2C bus:"));
        const connectorLine = lines.find(line => line.startsWith("DRM connector:"));
        if (!busLine || !connectorLine)
            return;

        const busMatch = busLine.match(/\/dev\/i2c-([0-9]+)/);
        const connector = root.normalizeConnectorName(connectorLine.split(":").slice(1).join(":"));
        if (!busMatch || connector.length === 0)
            return;

        const next = pendingDdcMonitors.slice();
        next.push({
            name: connector,
            busNum: busMatch[1]
        });
        pendingDdcMonitors = next;
    }

    function initializeMonitor(index) {
        if (index >= root.monitors.length)
            return;
        root.monitors[index].initialize();
    }

    Process {
        id: ddcDetectProcess

        command: ["ddcutil", "detect", "--brief"]
        property bool settled: false

        stdout: SplitParser {
            splitMarker: "\n\n"
            onRead: data => root.parseDdcBlock(data)
        }

        function finishDetection() {
            if (ddcDetectProcess.running)
                return;
            if (!ddcDetectProcess.settled) {
                ddcDetectProcess.settled = true;
                root.ddcMonitors = root.pendingDdcMonitors;
                root.pendingDdcMonitors = [];
                root.initializeMonitor(0);
            }
            if (root.ddcRescanPending)
                root.startDdcDetection();
        }

        onRunningChanged: {
            if (ddcDetectProcess.running)
                return;
            Qt.callLater(ddcDetectProcess.finishDetection);
        }

        onExited: ddcDetectProcess.finishDetection()
    }

    Component {
        id: monitorComponent

        QtObject {
            id: monitor

            required property var screen
            readonly property string screenName: screen ? screen.name : ""
            property bool isDdc: false
            property string busNum: ""
            property int rawMaxBrightness: 100
            property real brightness: 0
            property bool ready: false
            property bool hasReading: false
            property bool reading: false
            // A sysfs sample represents one panel. Don't display its level
            // or send its commands on a second, unsupported external screen.
            readonly property bool useBacklight: !isDdc && (!root.panel || root.panel === monitor)
            // A completed probe also advances discovery on unsupported outputs.
            // Only a valid sample enables input, including a genuine zero.
            readonly property bool available: ready && hasReading

            function initialize() {
                ready = false;
                hasReading = false;

                const connectorName = root.normalizeConnectorName(screenName);
                const match = root.ddcMonitors.find(m => root.normalizeConnectorName(m.name) === connectorName);
                isDdc = !!match;
                busNum = match ? match.busNum : "";
                refresh();
            }

            function applyBacklight() {
                if (!useBacklight || !backlightState.available) {
                    hasReading = false;
                    return;
                }
                const changed = hasReading && Math.abs(brightness - backlightState.brightness) > 0.0001;
                rawMaxBrightness = backlightState.maxBrightness;
                brightness = backlightState.brightness;
                hasReading = true;
                if (changed)
                    root.brightnessChanged();
            }

            function finishRead() {
                reading = false;
                if (ready)
                    return;
                ready = true;
                const index = root.monitors.indexOf(monitor);
                if (index >= 0)
                    root.initializeMonitor(index + 1);
            }

            function refresh() {
                if (!isDdc) {
                    applyBacklight();
                    finishRead();
                    return;
                }
                reading = true;
                readProcess.command = ["ddcutil", "-b", busNum, "getvcp", "10", "--brief"];
                readProcess.running = true;
            }

            function setBrightness(value, allowZero) {
                if (!available || !Number.isFinite(value))
                    return;
                const next = Math.max(allowZero ? 0 : 0.01, Math.min(1, value));
                if (brightness === next)
                    return;
                brightness = next;
                root.brightnessChanged();
                if (isDdc)
                    ddcSetTimer.restart();
                else
                    syncBrightness();
            }

            function syncBrightness() {
                if (!available || !root.monitors.includes(monitor))
                    return;
                const safeBrightness = Math.max(0, Math.min(1, brightness));
                if (isDdc) {
                    const rawValue = Math.max(1, Math.floor(safeBrightness * rawMaxBrightness));
                    setProcess.exec(["ddcutil", "-b", busNum, "setvcp", "10", String(rawValue)]);
                    return;
                }

                const percent = Math.round(safeBrightness * 100);
                setProcess.exec(root.backlightCommand(percent));
            }

            readonly property Process readProcess: Process {
                stdout: StdioCollector { id: ddcOutput }
                onExited: code => {
                    const sample = code === 0 ? root.parseDdcBrightness(ddcOutput.text) : null;
                    if (sample) {
                        monitor.rawMaxBrightness = sample.max;
                        monitor.brightness = sample.value;
                    }
                    monitor.hasReading = !!sample;
                    monitor.finishRead();
                }
            }

            readonly property Process setProcess: Process {
                onExited: code => {
                    if (!monitor.isDdc)
                        backlightState.refresh();
                    else if (code !== 0) {
                        monitor.hasReading = false;
                        monitor.refresh();
                    }
                }
            }

            readonly property Timer ddcSetTimer: Timer {
                id: ddcSetTimer

                interval: 300
                running: false
                repeat: false
                onTriggered: monitor.syncBrightness()
            }
        }
    }

    Component.onDestruction: {
        if (ddcDetectProcess)
            ddcDetectProcess.running = false;
    }
}
