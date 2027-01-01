import qs.services
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import "../common"
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults
import "../host/BarPalette.js" as BarPalette

MouseArea {
    id: root
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property bool vertical: false
    readonly property bool showPercent: BarWidgetDefaults.option("battery", root.widgetEntry, "showPercent")
    readonly property bool showPower: BarWidgetDefaults.option("battery", root.widgetEntry, "showPower")
    readonly property string displayMode: BarWidgetDefaults.option("battery", root.widgetEntry, "displayMode")
    readonly property int warningThreshold: BarWidgetDefaults.option("battery", root.widgetEntry, "warningThreshold")
    readonly property bool hideIfNotDetected: BarWidgetDefaults.option("battery", root.widgetEntry, "hideIfNotDetected")
    readonly property bool hideIfIdle: BarWidgetDefaults.option("battery", root.widgetEntry, "hideIfIdle")
    readonly property var chargeState: Battery.chargeState
    readonly property bool isCharging: Battery.isCharging
    readonly property bool isPluggedIn: Battery.isPluggedIn
    readonly property real percentage: Battery.percentage
    readonly property bool isLow: Battery.hasPercentage && (percentage * 100) <= Math.max(20, root.warningThreshold)
    readonly property bool useHoverPill: root.displayMode === "hoverPill" || root.displayMode === "iconOnly"
    readonly property real contentCross: BarScale.capsuleCross(root.widgetBar, root.widgetEntry, root.vertical)
    readonly property string pillIconName: {
        if (root.isCharging)
            return "battery_android_frame_bolt";
        if (!Battery.hasPercentage)
            return "battery_android_question";
        if (root.percentage >= 0.95)
            return "battery_android_full";
        if (root.percentage >= 0.8)
            return "battery_android_frame_5";
        if (root.percentage >= 0.6)
            return "battery_android_frame_4";
        if (root.percentage >= 0.4)
            return "battery_android_frame_3";
        if (root.percentage >= 0.2)
            return "battery_android_frame_2";
        if (root.percentage > 0.1)
            return "battery_android_frame_1";
        return "battery_android_frame_alert";
    }
    // Wattage line: UPower energyRate (W) while a cable is attached.
    readonly property string powerText: root.isPluggedIn && Battery.hasEnergyRate ? Math.round(Battery.energyRate) + " W" : ""
    readonly property string displayText: root.showPercent ? Battery.percentageLabel : ""
    readonly property bool idleHidden: root.hideIfIdle && root.percentage >= 0.99 && !root.isCharging
    readonly property bool barWidgetVisible: (!root.hideIfNotDetected || Battery.available) && !root.idleHidden
    readonly property bool circularWhenCompact: root.useHoverPill && hoverPill.circularWhenCompact
    readonly property real expansion: root.useHoverPill && hoverPill.hasIcon ? hoverPill.fraction : 1
    readonly property bool hasRightAction: String(BarWidgetDefaults.option("battery", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    visible: root.barWidgetVisible

    implicitWidth: !root.barWidgetVisible ? 0 : (root.useHoverPill ? hoverPill.implicitWidth : (vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : batteryProgress.valueBarWidth + 8 + (powerLabel.visible ? powerLabel.implicitWidth + 4 : 0)))
    implicitHeight: !root.barWidgetVisible ? 0 : (root.useHoverPill ? hoverPill.implicitHeight : (vertical ? batteryProgress.valueBarWidth + 8 : 26))

    readonly property bool clickForDetails: !root.barAxes.hoverPopouts
    hoverEnabled: !root.clickForDetails

    acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
    onClicked: mouse => {
        if (BarWidgetActions.dispatchMouse("battery", root.widgetEntry, mouse.button))
            mouse.accepted = true;
        else if (mouse.button === Qt.LeftButton && root.clickForDetails)
            batteryPopup.togglePinned();
    }

    ClippedProgressBar {
        id: batteryProgress
        visible: !root.useHoverPill
        font.pixelSize: Math.min(root.vertical && root.percentage >= 1 ? 10 : 12, M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry))
        anchors.centerIn: parent
        // With the wattage line attached, the pill+label group stays
        // optically centered (offset half the extra width).
        anchors.horizontalCenterOffset: powerLabel.visible ? -(powerLabel.implicitWidth + 4) / 2 : 0
        value: root.percentage
        text: root.displayText
        rotation: root.vertical ? -90 : 0
        highlightColor: (isLow && !isCharging) ? M3Tokens.color.m3error : (root.contentColorOverridden || !useMask ? root.contentColor : BarPalette.pillInk("battery", M3Tokens.color, ColorUtils))
        Item {
            parent: batteryProgress.useMask ? null : batteryProgress.contentItem
            anchors.centerIn: parent
            width: batteryProgress.valueBarWidth
            height: batteryProgress.valueBarHeight
            // Horizontal
            Loader {
                id: rowLoader
                active: !root.vertical
                visible: active
                anchors.centerIn: parent
                sourceComponent: RowLayout {
                    spacing: 0
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.topMargin: 2
                        Layout.leftMargin: -2
                        Layout.rightMargin: -2
                        fill: 1
                        text: "bolt"
                        iconSize: Math.min(12, M3Tokens.dp(12) * BarScale.iconFor(root.widgetBar, root.widgetEntry))
                        color: batteryProgress.highlightColor
                        visible: root.isCharging && root.percentage < 1
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.topMargin: 2
                        font: batteryProgress.font
                        color: batteryProgress.highlightColor
                        text: batteryProgress.text
                    }
                }
            }
            // Vertical
            Loader {
                id: colLoader
                active: root.vertical
                visible: active
                anchors.centerIn: parent
                sourceComponent: ColumnLayout {
                    rotation: 90
                    spacing: -7
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        fill: 1
                        text: "bolt"
                        Layout.topMargin: 4
                        iconSize: Math.min(12, M3Tokens.dp(12) * BarScale.iconFor(root.widgetBar, root.widgetEntry))
                        color: batteryProgress.highlightColor
                        visible: root.isCharging && root.percentage < 1
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: root.isCharging ? 2 : 4
                        font: batteryProgress.font
                        color: batteryProgress.highlightColor
                        text: batteryProgress.text
                    }
                }
            }
        }
    }

    BarHoverPill {
        id: hoverPill
        pressed: root.containsPress
        visible: root.useHoverPill
        anchors.centerIn: parent
        widgetEntry: root.widgetEntry
        widgetBar: root.widgetBar
        vertical: root.vertical
        displayMode: root.displayMode === "iconOnly" ? "alwaysHide" : "onhover"
        icon: root.pillIconName
        text: root.showPercent ? Battery.percentageText : ""
        suffix: root.showPower && root.powerText !== "" ? ` · ${root.powerText}` : ""
        tooltipText: Battery.percentageText + (root.powerText !== "" ? " • " + root.powerText : "")
        iconColor: (root.isLow && !root.isCharging) ? M3Tokens.color.m3error : (root.iconColorOverridden ? root.iconColor : root.contentColor)
        textColor: root.contentColor
    }

    BatteryPopup {
        widgetEntry: root.widgetEntry
        id: batteryPopup
        widgetBar: root.widgetBar
        hoverTarget: root
        hoverActivates: !root.clickForDetails
        closeOnOutsideClick: root.clickForDetails
        onRequestClose: pinnedOpen = false
    }

    // D4b showPower: the wattage line rides beside the pill while a cable
    // is attached (UPower energyRate).
    StyledText {
        id: powerLabel

        visible: !root.useHoverPill && !root.vertical && root.showPower && root.isPluggedIn && root.powerText !== ""
        anchors.left: batteryProgress.right
        anchors.leftMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        text: root.powerText
        color: root.contentColorOverridden ? root.contentColor : Appearance.colors.colOnLayer1
        font.pixelSize: Math.min(BarScale.textLimit(root.contentCross, 1), M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry))
        font.features: ({
                "tnum": 1
            })
    }
}
