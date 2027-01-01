import QtQuick
import QtQuick.Layouts
import qs.services
import qs.commons
import qs.commons.i18n
import qs.ui
import M3Shapes
import "../common"
import "../components"

StyledPopup {
    id: root
    preferredBodyWidth: 300

    property real downloadSpeed: 0
    property real uploadSpeed: 0
    property real downloadedBytes: 0
    property real uploadedBytes: 0

    readonly property var activeNet: NetworkService.activeNetwork
    property string interfaceName: activeNet?.deviceName || ""
    property string localAddress: activeNet?.address || ""
    property string gatewayAddress: activeNet?.gateway || ""
    property string macAddress: activeNet?.deviceAddress || ""

    readonly property bool hasInterfaceDetails: interfaceName.length > 0 || localAddress.length > 0 || gatewayAddress.length > 0 || macAddress.length > 0

    readonly property bool wifiConnected: NetworkService.wifiConnected
    readonly property bool wiredConnected: activeNet !== null && activeNet !== undefined && activeNet.type === "wired"
    readonly property string connectionName: {
        if (wiredConnected)
            return NetworkService.activeConnection;
        if (wifiConnected)
            return NetworkService.activeSsid || NetworkService.activeConnection;
        return I18n.tr("Not connected");
    }
    readonly property string connectionDetails: {
        if (wiredConnected)
            return I18n.tr("Ethernet · Connected");
        if (wifiConnected) {
            const strength = NetworkService.signalStrength > 0 ? ` · ${NetworkService.signalStrength}%` : "";
            return `${I18n.tr("Wi-Fi")}${strength}`;
        }
        if (NetworkService.busy || NetworkService.wifiConnecting)
            return I18n.tr("Connecting");
        if (!NetworkService.wifiEnabled)
            return I18n.tr("Wi-Fi disabled");
        if (NetworkService.limitedConnectivity)
            return I18n.tr("Limited connection");
        return I18n.tr("Disconnected");
    }
    readonly property string materialSymbol: NetworkService.wifiMaterialSymbol

    function formatRate(rate) {
        return formatBytes(rate, "/s");
    }

    function formatTotal(bytes) {
        return formatBytes(bytes, "");
    }

    function formatBytes(bytes, suffix) {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let value = Math.max(0, Number(bytes) || 0);
        let unitIndex = 0;

        while (value >= 1024 && unitIndex < units.length - 1) {
            value /= 1024;
            unitIndex++;
        }

        const precision = unitIndex > 0 && value < 100 ? 1 : 0;
        return `${value.toFixed(precision)} ${units[unitIndex]}${suffix}`;
    }

    component SpeedCard: Rectangle {
        id: card

        required property string label
        required property string iconName
        required property real speed
        required property real total
        required property color accentColor

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        implicitWidth: Math.round(145 * Math.max(1, root.textScale))
        implicitHeight: cardContent.implicitHeight + 20
        radius: Appearance.rounding.small
        color: Appearance.colors.colSurfaceContainerLow

        ColumnLayout {
            id: cardContent
            anchors {
                fill: parent
                margins: 10
            }
            spacing: 1

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                MaterialSymbol {
                    text: card.iconName
                    iconSize: M3Tokens.dp(16) * root.glyphScale
                    color: card.accentColor
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: card.label
                    color: Appearance.colors.colOnSurfaceVariant
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * root.textScale
                    font.weight: Font.Medium
                }

            }

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: Math.min(font.pixelSize, M3Tokens.type.baseline.bodySmall.size)
                elide: Text.ElideRight
                text: root.formatRate(card.speed)
                color: Appearance.colors.colOnSurfaceVariant
                font.pixelSize: M3Tokens.type.baseline.bodyLarge.size * root.textScale
                font.weight: Font.DemiBold
                font.features: {
                    "tnum": 1
                }
            }

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: `${root.formatTotal(card.total)} ${I18n.tr("this session")}`
                color: Appearance.colors.colOnSurfaceVariant
                opacity: 0.6
                font.pixelSize: M3Tokens.type.baseline.labelSmall.size * root.textScale
            }
        }
    }

    ColumnLayout {
        width: root.bodyWidth
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 3
            Layout.rightMargin: 5
            spacing: 7

            MaterialShapeWrappedMaterialSymbol {
                shape: MaterialShape.Shape.Circle
                text: root.materialSymbol
                iconSize: M3Tokens.dp(16) * root.glyphScale
                implicitSize: 36
                color: Appearance.colors.colPrimaryContainer
                colSymbol: M3Tokens.color.m3onPrimaryContainer
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: -3

                StyledText {
                    Layout.minimumWidth: 0
                    textFormat: Text.PlainText
                    text: root.connectionName
                    font.pixelSize: M3Tokens.type.baseline.bodyLarge.size * root.textScale
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnSurfaceVariant
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: root.connectionDetails
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * root.textScale
                    color: Appearance.colors.colOnSurfaceVariant
                    opacity: 0.6
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            SpeedCard {
                label: I18n.tr("Upload")
                iconName: "arrow_upward"
                speed: root.uploadSpeed
                total: root.uploadedBytes
                accentColor: Appearance.colors.colTertiary
            }

            SpeedCard {
                label: I18n.tr("Download")
                iconName: "arrow_downward"
                speed: root.downloadSpeed
                total: root.downloadedBytes
                accentColor: Appearance.colors.colPrimary
            }
        }

        GroupedList {
            visible: root.hasInterfaceDetails

            Layout.fillWidth: true
            bgcolor: Appearance.colors.colSurfaceContainerLow

            StyledPopupValueRow {
                rowWidth: root.bodyWidth - 16
                textScale: root.textScale
                glyphScale: root.glyphScale
                Layout.fillWidth: true
                visible: root.interfaceName.length > 0
                icon: "settings_ethernet"
                label: I18n.tr("Interface")
                value: root.interfaceName
            }

            StyledPopupValueRow {
                rowWidth: root.bodyWidth - 16
                textScale: root.textScale
                glyphScale: root.glyphScale
                Layout.fillWidth: true
                visible: root.localAddress.length > 0
                icon: "lan"
                label: I18n.tr("Local IP")
                value: root.localAddress
            }

            StyledPopupValueRow {
                rowWidth: root.bodyWidth - 16
                textScale: root.textScale
                glyphScale: root.glyphScale
                Layout.fillWidth: true
                visible: root.gatewayAddress.length > 0
                icon: "router"
                label: I18n.tr("Gateway")
                value: root.gatewayAddress
            }

            StyledPopupValueRow {
                rowWidth: root.bodyWidth - 16
                textScale: root.textScale
                glyphScale: root.glyphScale
                Layout.fillWidth: true
                visible: root.macAddress.length > 0
                icon: "fingerprint"
                label: I18n.tr("MAC address")
                value: root.macAddress
            }
        }
    }
}
