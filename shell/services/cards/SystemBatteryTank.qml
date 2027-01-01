import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.services
import "../../commons/SystemFormat.js" as Format
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root

    property color containerColor: Appearance.colors.colSecondaryContainer
    property color levelColor: Appearance.colors.colSecondary
    readonly property bool present: PowerService.present
    readonly property bool valueAvailable: root.present && Format.isNumber(PowerService.percentage)
    readonly property real chargePercent: root.valueAvailable ? PowerService.percentage * 100 : NaN
    readonly property real targetLevel: root.valueAvailable ? Math.max(0, Math.min(1, PowerService.percentage)) : 0
    property real animatedLevel: targetLevel
    readonly property bool animateFill: valueAvailable && M3Motion.detailActiveFor(root)
    readonly property real displayLevel: animateFill ? Math.max(0, Math.min(1, animatedLevel)) : targetLevel
    readonly property bool charging: PowerService.charging
    readonly property bool full: PowerService.full || (root.valueAvailable && root.chargePercent >= 100 && !root.charging)
    readonly property bool powerConnected: PowerService.powerConnected
    readonly property bool lowBattery: root.valueAvailable && root.chargePercent <= 15 && !root.powerConnected
    readonly property bool useEffects: GraphicsInfo.api !== GraphicsInfo.Software
    readonly property int inset: Math.max(4, Math.round(Math.min(M3Tokens.spacing.medium, batteryBody.width * 0.085)))
    readonly property int symbolSize: Math.round(Math.min(M3Tokens.dp(36), batteryBody.width * 0.24))
    readonly property real batteryIconCenterY: root.inset + root.symbolSize / 2
    readonly property bool compact: batteryBody.width - 2 * root.inset < M3Tokens.scaledSize(108)
    readonly property bool batteryIconCovered: root.displayLevel >= 1 - root.batteryIconCenterY / Math.max(1, batteryBody.height)
    readonly property real bodyRadius: Math.min(Appearance.rounding.extraLarge, batteryBody.width * 0.16)

    function batteryIconName() {
        if (!root.present || !root.valueAvailable)
            return "battery_unknown";

        const percent = root.chargePercent;
        if (root.charging) {
            if (percent <= 15)
                return "battery_charging_20";

            if (percent <= 35)
                return "battery_charging_30";

            if (percent <= 55)
                return "battery_charging_50";

            if (percent <= 70)
                return "battery_charging_60";

            if (percent <= 85)
                return "battery_charging_80";

            if (percent <= 95)
                return "battery_charging_90";

            return "battery_charging_full";
        }
        if (percent <= 5)
            return "battery_0_bar";

        if (percent <= 15)
            return "battery_1_bar";

        if (percent <= 30)
            return "battery_2_bar";

        if (percent <= 45)
            return "battery_3_bar";

        if (percent <= 60)
            return "battery_4_bar";

        if (percent <= 75)
            return "battery_5_bar";

        if (percent <= 90)
            return "battery_6_bar";

        return "battery_full";
    }

    function timingText() {
        if (root.full)
            return "—";

        if (root.charging)
            return Format.isNumber(PowerService.timeToFull) ? I18n.tr("Fully charged in ") + Format.duration(PowerService.timeToFull) : I18n.tr("Time to full is unknown");

        if (PowerService.discharging || !root.powerConnected)
            return Format.isNumber(PowerService.timeToEmpty) ? I18n.tr("Time remaining ") + Format.duration(PowerService.timeToEmpty) : I18n.tr("Remaining time is unknown");

        return I18n.tr("Plugged in, not charging");
    }

    function timeValue() {
        const seconds = root.charging ? PowerService.timeToFull
            : PowerService.discharging || !root.powerConnected ? PowerService.timeToEmpty : NaN;
        return Format.isNumber(seconds) ? Format.duration(seconds) : "—";
    }

    function powerText(shortForm) {
        if (!Format.isNumber(PowerService.changeRate))
            return shortForm ? "—" : I18n.tr("Power unknown");
        const value = Format.watts(Math.abs(PowerService.changeRate));
        if (shortForm)
            return value;
        return (root.powerConnected ? (root.charging ? I18n.tr("Charging ") : I18n.tr("Power "))
            : I18n.tr("Discharging ")) + value;
    }

    function statusText() {
        if (!root.present)
            return I18n.tr("Unavailable");

        if (root.full)
            return I18n.tr("Fully charged");

        if (root.charging)
            return I18n.tr("Charging");

        if (PowerService.discharging)
            return I18n.tr("Discharging");

        return root.powerConnected ? I18n.tr("Plugged in") : I18n.tr("Status unknown");
    }

    Accessible.name: I18n.tr("Battery,") + (root.present ? Format.percent(root.chargePercent, 0) + "，" + root.statusText() + "，" + (root.powerConnected ? I18n.tr("Plugged in") : I18n.tr("On battery")) : I18n.tr("No battery detected"))
    Accessible.description: root.present ? [root.full ? "" : root.timingText(), root.powerText(false),
        Format.isNumber(PowerService.healthPercentage) ? I18n.tr("Health ") + Format.percent(PowerService.healthPercentage, 0) : ""]
        .filter(value => value !== "").join("，") : ""

    Rectangle {
        id: bodyShadow

        anchors.fill: batteryBody
        visible: root.useEffects
        radius: root.bodyRadius
        color: root.containerColor
        layer.enabled: root.useEffects

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Appearance.applyAlpha(Appearance.colors.colShadow, 0.4)
            shadowBlur: 0.8
            shadowVerticalOffset: 4
            autoPaddingEnabled: true
        }
    }

    Rectangle {
        width: Math.max(34, Math.min(54, parent.width * 0.3))
        height: 12
        radius: 6
        // Match the body at its top edge, including the filled state.
        color: root.displayLevel >= 1 ? root.levelColor : root.containerColor

        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
        }
    }

    Rectangle {
        id: batteryBody

        radius: root.bodyRadius
        color: root.containerColor

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            bottom: parent.bottom
            leftMargin: 3
            rightMargin: 3
            topMargin: 8
            bottomMargin: 2
        }
    }

    BatteryContents {
        parent: batteryBody
        z: 1
        anchors.fill: parent
        anchors.margins: root.inset
        foregroundColor: Appearance.colors.colOnSecondaryContainer
    }

    // Item.clip is rectangular, so mask the liquid layer explicitly to the
    // Material rounded container at every charge level.
    Rectangle {
        id: roundedMask

        parent: batteryBody
        anchors.fill: parent
        radius: batteryBody.radius
        color: "white"
        visible: false
        layer.enabled: root.useEffects
    }

    Item {
        parent: batteryBody
        z: 2
        anchors.fill: parent
        layer.enabled: root.useEffects

        Item {
            id: levelClip

            height: parent.height * root.displayLevel
            clip: true
            visible: root.displayLevel > 0

            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }

            Rectangle {
                width: batteryBody.width
                height: batteryBody.height
                y: levelClip.height - height
                radius: root.useEffects ? 0 : root.bodyRadius
                color: root.levelColor

                BatteryContents {
                    anchors.fill: parent
                    anchors.margins: root.inset
                    foregroundColor: Appearance.colors.colOnSecondary
                    Accessible.ignored: true
                }
            }
        }

        layer.effect: OpacityMask {
            maskSource: roundedMask
        }
    }

    MaterialSymbol {
        parent: batteryBody
        z: 4
        text: root.batteryIconName()
        iconSize: root.symbolSize
        fill: 1
        color: {
            if (root.batteryIconCovered)
                return Appearance.colors.colOnSecondary;

            if (!root.present)
                return Appearance.colors.colOnSecondaryContainer;

            if (root.lowBattery)
                return Appearance.colors.colError;

            if (root.powerConnected)
                return Appearance.colors.colPrimary;

            return Appearance.colors.colSecondary;
        }

        anchors {
            top: parent.top
            right: parent.right
            margins: root.inset
        }

        Behavior on color {
            M3.ColorAnim {
                speed: M3Motion.fast
            }
        }
    }

    Behavior on animatedLevel {
        enabled: root.animateFill
        M3.SpatialAnim {
            speed: M3Motion.slow
            schemeOverride: "standard"
        }
    }

    component BatteryContents: Item {
        id: contents

        required property color foregroundColor

        StyledText {
            id: title
            width: Math.max(1, parent.width - root.symbolSize - M3Tokens.spacing.extraSmall)
            height: root.symbolSize
            fontSizeMode: Text.Fit
            minimumPixelSize: 10
            elide: Text.ElideRight
            text: I18n.tr("Battery")
            color: contents.foregroundColor
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleSmall.size)
            font.weight: Font.DemiBold

            anchors {
                left: parent.left
                top: parent.top
            }
        }

        ColumnLayout {
            visible: root.present
            spacing: Appearance.spacing.xSmall

            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                verticalCenterOffset: (title.height - footer.height) / 2
            }

            RowLayout {
                Layout.fillWidth: true
                visible: !root.full
                spacing: Appearance.spacing.xSmall

                MaterialSymbol {
                    text: "schedule"
                    iconSize: 15
                    Layout.preferredWidth: renderedIconSize
                    Layout.preferredHeight: renderedIconSize
                    fill: 0
                    color: contents.foregroundColor
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 10
                    text: root.compact ? root.timeValue() : root.timingText()
                    color: contents.foregroundColor
                    opacity: 0.78
                    font.family: Fonts.ui
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xSmall

                MaterialSymbol {
                    text: "electric_bolt"
                    iconSize: 15
                    Layout.preferredWidth: renderedIconSize
                    Layout.preferredHeight: renderedIconSize
                    color: contents.foregroundColor
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 10
                    text: root.powerText(root.compact)
                    color: contents.foregroundColor
                    opacity: 0.78
                    font.family: Fonts.numeric
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: Format.isNumber(PowerService.healthPercentage)
                spacing: Appearance.spacing.xSmall

                MaterialSymbol {
                    text: "health_and_safety"
                    iconSize: 15
                    Layout.preferredWidth: renderedIconSize
                    Layout.preferredHeight: renderedIconSize
                    color: contents.foregroundColor
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 10
                    text: (root.compact ? "" : I18n.tr("Health ")) + Format.percent(PowerService.healthPercentage, 0)
                    color: contents.foregroundColor
                    opacity: 0.78
                    font.family: Fonts.ui
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
                    elide: Text.ElideRight
                }
            }
        }

        StyledText {
            anchors.centerIn: parent
            width: parent.width
            height: parent.height * 0.35
            fontSizeMode: Text.Fit
            minimumPixelSize: 10
            visible: !root.present
            text: I18n.tr("No battery\ndetected")
            color: contents.foregroundColor
            opacity: 0.76
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleSmall.size)
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
        }

        ColumnLayout {
            id: footer
            visible: root.present
            spacing: 0

            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }

            StyledText {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                horizontalAlignment: Text.AlignRight
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 10
                elide: Text.ElideRight
                text: root.present ? root.statusText() : I18n.tr("Unavailable")
                color: contents.foregroundColor
                opacity: 0.74
                font.family: Fonts.ui
                font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            }

            RowLayout {
                Layout.preferredWidth: Math.min(contents.width, M3Tokens.scaledSize(88))
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignRight
                spacing: Appearance.spacing.xSmall

                MaterialSymbol {
                    text: root.powerConnected ? "power" : "power_off"
                    iconSize: Math.min(M3Tokens.dp(22), contents.width * 0.18)
                    Layout.preferredWidth: renderedIconSize
                    Layout.preferredHeight: renderedIconSize
                    fill: 1
                    color: contents.foregroundColor
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: Math.min(M3Tokens.scaledSize(32), contents.height * 0.18)
                    horizontalAlignment: Text.AlignRight
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 10
                    text: root.present ? Format.percent(root.chargePercent, 0) : "—"
                    color: contents.foregroundColor
                    font.family: Fonts.numeric
                    font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.headlineSmall.size)
                    font.weight: Font.Bold
                }
            }
        }
    }
}
