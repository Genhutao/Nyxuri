import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import M3Shapes
import qs.commons
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string label: ""
    property string iconName: "monitoring"
    property string valueText: "—"
    property string supportingText: ""
    property string detailText: ""
    property string temperatureText: ""
    property real usage: -1
    property int shapeOverride: -999
    property var trendValues: []
    property bool chartActive: visible
    property int updateInterval: 1000
    property real decorationSize: 70
    property real valueSize: M3Tokens.scaledSize(M3Tokens.type.baseline.displaySmall.size)
    property color containerColor: Appearance.colors.colPrimaryContainer
    property color foregroundColor: Appearance.colors.colOnPrimaryContainer
    property color accentColor: Appearance.colors.colPrimary
    property color accentForegroundColor: Appearance.colors.colOnPrimary

    readonly property real normalizedUsage: Math.max(0, Math.min(1, root.usage))
    readonly property bool dense: root.width < 210 || root.height < 190
    readonly property int inset: Math.round(Math.min(root.height * 0.065,
        root.dense ? M3Tokens.spacing.small : M3Tokens.spacing.medium))
    readonly property int resolvedShape: {
        if (root.shapeOverride !== -999)
            return root.shapeOverride;
        if (root.usage < 0)
            return MaterialShape.Cookie4Sided;
        if (root.normalizedUsage >= 0.82)
            return MaterialShape.SoftBurst;
        if (root.normalizedUsage >= 0.48)
            return MaterialShape.Sunny;
        return MaterialShape.Cookie4Sided;
    }

    radius: Appearance.rounding.extraLarge
    color: root.containerColor
    clip: true
    layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.width
            height: root.height
            radius: root.radius
        }
    }
    Accessible.name: [root.label, root.valueText, root.detailText, root.supportingText, root.temperatureText].filter(function (value) {
        return String(value || "").length > 0;
    }).join("，")

    Behavior on color {
        M3.ColorAnim {
            speed: M3Motion.fast
        }
    }

    MaterialShape {
        id: metricShape

        anchors {
            right: parent.right
            bottom: parent.bottom
            rightMargin: root.layer.enabled ? -implicitSize * 0.18 : root.inset + implicitSize * 0.12
            bottomMargin: root.layer.enabled ? -implicitSize * 0.2 : root.inset + implicitSize * 0.12
        }
        implicitSize: Math.min(root.width * 0.38, root.height * (root.layer.enabled ? 0.42 : 0.25),
            root.decorationSize * (1.08 + root.normalizedUsage * 0.14))
        rotation: 18
        shape: root.resolvedShape
        color: root.accentColor
        animationDuration: M3Motion.spatialSpec(M3Motion.slow).duration
        animationEasing: Easing.OutBack
        z: 4
        Accessible.name: root.label + I18n.tr(" icon")

        Behavior on implicitSize {
            enabled: M3Motion.detailActiveFor(root)
            M3.SpatialAnim {
                speed: M3Motion.slow
            }
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: root.iconName
            color: root.accentForegroundColor
            iconSize: Math.min(metricShape.implicitSize * 0.64, root.dense ? 21 : 25)
            fill: 1
        }
    }

    Row {
        id: temperatureBadge

        visible: root.temperatureText.length > 0
        spacing: 3
        z: 5

        anchors {
            top: parent.top
            right: parent.right
            topMargin: root.inset
            rightMargin: root.inset
        }

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: "thermostat"
            color: root.foregroundColor
            iconSize: M3Tokens.dp(root.dense ? 14 : 16)
            fill: 1
            opacity: 0.78
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            text: root.temperatureText
            color: root.foregroundColor
            font.family: Fonts.numeric
            font.pixelSize: root.dense ? M3Tokens.scaledSize(M3Tokens.type.baseline.titleSmall.size) : M3Tokens.scaledSize(M3Tokens.type.baseline.titleMedium.size)
            font.weight: Font.DemiBold
            opacity: 0.84
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: root.inset
        }
        spacing: root.dense ? 2 : Appearance.spacing.xSmall

        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.rightMargin: temperatureBadge.visible ? temperatureBadge.width + root.inset : 0
            Layout.preferredHeight: Math.min(root.height * 0.24, M3Tokens.scaledSize(root.dense ? 24 : 30))
            fontSizeMode: Text.Fit
            minimumPixelSize: 10
            verticalAlignment: Text.AlignVCenter
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            text: root.label
            color: root.foregroundColor
            font.family: Fonts.ui
            font.pixelSize: root.dense ? M3Tokens.scaledSize(M3Tokens.type.baseline.titleMedium.size + 2) : M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
            font.weight: Font.Bold
            elide: Text.ElideRight
        }

        Text {
            Layout.maximumWidth: Math.max(48, root.width - root.decorationSize - Appearance.spacing.large)
            visible: !root.dense && text.length > 0
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            text: root.detailText
            color: root.foregroundColor
            opacity: 0.72
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
            elide: Text.ElideRight
        }

        SystemSparkline {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: root.dense ? Appearance.spacing.xSmall : 0
            Layout.minimumHeight: visible ? Math.min(root.dense ? 42 : 46, root.height * 0.13) : 0
            visible: root.trendValues.length > 1 && root.height >= 112
            values: root.trendValues
            historyLength: 60
            updateInterval: root.updateInterval
            maximum: 0
            scaleHeadroom: 1.2
            showGuideLines: false
            active: root.chartActive
            accessibilityName: root.label + I18n.tr(" trend over the last minute")
            accessibilityDescription: I18n.tr("Current value ") + root.valueText
            lineColor: ColorUtils.readableAccentInk(root.accentColor, root.containerColor, 3, root.foregroundColor)
            baselineColor: Appearance.applyAlpha(root.foregroundColor, 0.2)
            lineWidth: 2.2
            fillOpacity: 0.12
        }

        Item {
            Layout.fillHeight: true
            visible: root.trendValues.length <= 1 || root.height < 112
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.xSmall

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.rightMargin: metricShape.implicitSize * (root.layer.enabled ? 0.8 : 1.28)
                Layout.preferredHeight: Math.min(root.height * 0.32, Math.ceil(root.valueSize * 1.32))
                fontSizeMode: Text.Fit
                minimumPixelSize: 10
                verticalAlignment: Text.AlignVCenter
                renderType: Fonts.renderType
                font.hintingPreference: Fonts.hintingPreference
                text: root.valueText
                color: root.foregroundColor
                font.family: Fonts.numeric
                font.pixelSize: root.valueSize
                font.weight: Font.Bold
                elide: Text.ElideRight

                Behavior on color {
                    M3.ColorAnim {
                        speed: M3Motion.fast
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.rightMargin: root.decorationSize * 0.5
            visible: !root.dense && text.length > 0
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            text: root.supportingText
            color: root.foregroundColor
            opacity: 0.74
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.bodySmall.size)
            elide: Text.ElideRight
        }
    }
}
