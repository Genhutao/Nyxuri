import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import "../common"
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

MouseArea {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: false

    readonly property string configuredDisplayMode: String(BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "displayMode") || "always")
    readonly property bool showIcon: BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "showIcon") !== false
    readonly property string configuredIcon: String(BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "iconName") || "")
    readonly property bool compactCollapsed: root.configuredDisplayMode === "alwaysHide" || (root.configuredDisplayMode === "onhover" && !root.containsMouse)
    readonly property bool circularWhenCompact: root.compactCollapsed
    readonly property bool hasRightAction: String(BarWidgetDefaults.option("networkSpeed", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction
    readonly property real contentCross: BarScale.capsuleCross(root.widgetBar, root.widgetEntry, root.vertical)
    readonly property real arrowSize: Math.min(Math.floor(root.contentCross * (root.vertical ? 0.34 : 0.45)), M3Tokens.dp(root.vertical ? 11 : 12) * BarScale.iconFor(root.widgetBar, root.widgetEntry))
    readonly property real rateSize: Math.min(root.vertical ? 14 : Math.max(8, Math.floor((root.contentCross + 3) * 0.4)), M3Tokens.type.baseline.labelSmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry))

    property real downloadBytesPerSecond: SystemMonitorService.network?.downloadBytesPerSecond ?? 0
    property real uploadBytesPerSecond: SystemMonitorService.network?.uploadBytesPerSecond ?? 0
    property real downloadedBytes: SystemMonitorService.network?.receivedBytes ?? 0
    property real uploadedBytes: SystemMonitorService.network?.transmittedBytes ?? 0

    Component.onCompleted: SystemMonitorService.setConsumerModules("bar-network-speed", ["network"])
    Component.onDestruction: SystemMonitorService.clearConsumer("bar-network-speed")

    implicitWidth: root.vertical ? Math.max(24, (root.compactCollapsed ? compactSym.implicitWidth : speedColumn.width)) : (root.compactCollapsed ? compactSym.implicitWidth : speedColumn.implicitWidth)
    implicitHeight: root.vertical ? (root.compactCollapsed ? compactSym.implicitHeight : speedColumn.implicitHeight) : Math.max(20, root.compactCollapsed ? compactSym.implicitHeight : speedColumn.implicitHeight)

    readonly property bool clickForDetails: !root.barAxes.hoverPopouts
    hoverEnabled: true
    acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)

    onClicked: mouse => {
        if (BarWidgetActions.dispatchMouse("networkSpeed", root.widgetEntry, mouse.button))
            return;
        if (mouse.button === Qt.LeftButton && root.clickForDetails)
            networkPopup.togglePinned();
    }

    function formatRate(rate, compact) {
        const units = compact ? ["B", "K", "M", "G"] : ["B/s", "KB/s", "MB/s", "GB/s"];
        let value = Math.max(0, Number(rate) || 0);
        let unitIndex = 0;
        while (value >= (compact ? 1000 : 1024) && unitIndex < units.length - 1) {
            value /= 1024;
            unitIndex++;
        }
        const precision = unitIndex > 0 && value < (compact ? 10 : 100) ? 1 : 0;
        const digits = value.toFixed(precision);
        return (compact ? digits.replace(/\.0$/, "") : digits + " ") + units[unitIndex];
    }

    TextMetrics {
        id: maxRateMetrics
        font.pixelSize: root.rateSize
        font.family: Appearance.font.monospace
        text: root.vertical ? "8.8M" : "1023 KB/s"
    }

    MaterialSymbol {
        id: compactSym
        visible: root.compactCollapsed
        anchors.centerIn: parent
        text: root.configuredIcon !== "" ? root.configuredIcon : "speed"
        iconSize: Math.min(root.contentCross, M3Tokens.dp(16) * BarScale.iconFor(root.widgetBar, root.widgetEntry))
        color: root.iconColorOverridden ? root.iconColor : root.contentColor
    }

    component SpeedLine: RowLayout {
        id: speedLine
        required property string iconName
        required property real rate
        required property color accentColor
        readonly property string rateText: root.formatRate(rate, root.vertical)

        Layout.fillWidth: true
        spacing: 2

        MaterialSymbol {
            visible: root.showIcon
            text: speedLine.iconName
            iconSize: root.arrowSize
            fill: 1
            color: root.iconColorOverridden ? root.iconColor : speedLine.accentColor
            Layout.alignment: Qt.AlignVCenter
        }

        StyledText {
            Layout.preferredWidth: maxRateMetrics.width
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.min(font.pixelSize, 8)
            horizontalAlignment: Text.AlignRight
            text: speedLine.rateText
            font.pixelSize: root.rateSize
            font.family: Appearance.font.monospace
            font.features: ({
                    tnum: 1
                })
            color: root.contentColor
            Layout.alignment: Qt.AlignVCenter
        }
    }

    ColumnLayout {
        id: speedColumn
        visible: !root.compactCollapsed
        anchors.centerIn: parent
        width: root.vertical ? Math.min(implicitWidth, Math.max(root.contentCross, PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) - 4)) : implicitWidth
        spacing: -3

        SpeedLine {
            iconName: "arrow_upward"
            rate: root.uploadBytesPerSecond
            accentColor: Appearance.colors.colTertiary
        }

        SpeedLine {
            iconName: "arrow_downward"
            rate: root.downloadBytesPerSecond
            accentColor: Appearance.colors.colPrimary
        }
    }

    NetworkSpeedPopup {
        widgetEntry: root.widgetEntry
        id: networkPopup
        widgetBar: root.widgetBar
        hoverTarget: root
        hoverActivates: !root.clickForDetails
        closeOnOutsideClick: root.clickForDetails
        onRequestClose: pinnedOpen = false
        downloadSpeed: root.downloadBytesPerSecond
        uploadSpeed: root.uploadBytesPerSecond
        downloadedBytes: root.downloadedBytes
        uploadedBytes: root.uploadedBytes
    }
}
