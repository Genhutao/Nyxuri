import qs.services
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import "../common"
import "../components"

StyledPopup {
    id: root
    preferredBodyWidth: 326

    function formatTime(seconds) {
        var h = Math.floor(seconds / 3600);
        var m = Math.floor((seconds % 3600) / 60);
        if (h > 0)
            return `${h}h, ${m}m`;
        return `${m}m`;
    }

    readonly property bool showTime: !Battery.isFull && Battery.energyRate > 0.01
        && (Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty) > 0

    ColumnLayout {
        width: root.bodyWidth
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 3
            spacing: 7

            MaterialShapeWrappedMaterialSymbol {
                shape: MaterialShapeCanvas.Shape.ClamShell
                text: "battery_android_full"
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
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideRight
                    text: I18n.tr("Battery")
                    font {
                        weight: Font.Medium
                        pixelSize: M3Tokens.type.baseline.bodyLarge.size * root.textScale
                    }
                    color: Appearance.colors.colOnSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    elide: Text.ElideMiddle
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * root.textScale
                    color: Appearance.colors.colOnSurfaceVariant
                    opacity: 0.6
                    text: {
                        if (!Battery.available)
                            return I18n.tr("Unavailable");
                        if (Battery.isFull)
                            return I18n.tr("Fully charged");
                        if (Battery.isCharging)
                            return I18n.tr("Charging") + (root.showTime ? " · " + formatTime(Battery.timeToFull) : "");
                        if (Battery.isPluggedIn)
                            return I18n.tr("Plugged in");
                        return root.showTime ? I18n.tr("Time to empty") + " · " + formatTime(Battery.timeToEmpty) : I18n.tr("On battery");
                    }
                }
            }

            StyledText {
                Layout.rightMargin: 8
                font.pixelSize: M3Tokens.type.baseline.titleLarge.size * root.textScale
                font.weight: Font.Bold
                color: Appearance.colors.colPrimary
                text: Battery.percentageText
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ResourceCard {
                textScale: root.textScale
                glyphScale: root.glyphScale
                label: I18n.tr("Health")
                warnOnHighUsage: false
                iconText: "heart_check"
                iconShape: MaterialShapeCanvas.Shape.Clover4Leaf
                available: Battery.hasHealth
                value: Battery.health / 100
                sublabel: Battery.chargeCycles > 0 ? `${Battery.chargeCycles} ${I18n.tr("cycles")}` : I18n.tr("N/A")
                sublabelColor: Appearance.colors.colOnSurfaceVariant
                cardWidth: Math.max(1, Math.floor((root.bodyWidth - 6) / 2))
            }

            ResourceCard {
                textScale: root.textScale
                glyphScale: root.glyphScale
                label: Battery.isCharging ? I18n.tr("Charging") : I18n.tr("Draw")
                iconText: "bolt"
                iconShape: MaterialShapeCanvas.Shape.Pentagon
                available: Battery.hasEnergyRate
                value: Math.min(Battery.energyRate / 60, 1.0)
                sublabel: Battery.isFull ? I18n.tr("Full") : `${Battery.energyRate.toFixed(2)}W`
                sublabelColor: Appearance.colors.colOnSurfaceVariant
                cardWidth: Math.max(1, Math.floor((root.bodyWidth - 6) / 2))
            }
        }
    }
}
