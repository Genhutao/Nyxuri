import qs.services
import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import "../common"
import "../../../commons/DateFormat.js" as DateFormat

StyledPopup {
    id: root
    preferredBodyWidth: 410
    property var today: new Date()
    readonly property string language: I18nService.language
    readonly property var dateLocale: Qt.locale(root.language)

    onActiveChanged: SystemIdentityService.setUptimeConsumer("bar.clock-popup", root.active)
    Component.onCompleted: SystemIdentityService.setUptimeConsumer("bar.clock-popup", root.active)
    Component.onDestruction: SystemIdentityService.setUptimeConsumer("bar.clock-popup", false)

    function usageColor(value) {
        if (value > 0.9)
            return Appearance.colors.colError;
        if (value > 0.6)
            return Appearance.m3colors.m3tertiary;
        return Appearance.colors.colPrimary;
    }

    ColumnLayout {
        id: popupColumn
        spacing: Appearance.sizes.spacingSmall
        width: root.bodyWidth

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: 7
                delegate: Rectangle {
                    required property int index

                    readonly property var date: {
                        const today = root.today;
                        const dow = today.getDay();
                        const d = new Date(today);
                        d.setDate(today.getDate() - dow + index);
                        return d;
                    }
                    readonly property bool isToday: {
                        const t = root.today;
                        return date.getDate() === t.getDate() && date.getMonth() === t.getMonth() && date.getFullYear() === t.getFullYear();
                    }

                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: Math.round(60 * Math.max(1, root.textScale))
                    radius: Appearance.rounding.normal
                    color: isToday ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSurfaceContainerHigh

                    ColumnLayout {
                        anchors.centerIn: parent
                        width: Math.max(1, parent.width - 2)
                        spacing: 2

                        StyledText {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            horizontalAlignment: Text.AlignHCenter
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: Math.min(font.pixelSize, M3Tokens.type.baseline.labelSmall.size)
                            elide: Text.ElideRight
                            text: DateFormat.isChinese(root.language) ? DateFormat.shortWeekdays(root.language)[date.getDay()]
                                : date.toLocaleDateString(root.dateLocale, "ddd").slice(0, 2)
                            font.pixelSize: M3Tokens.type.baseline.bodySmall.size * root.textScale
                            color: isToday ? M3Tokens.color.m3onPrimaryContainer : Appearance.colors.colOnSurfaceVariant
                            font.weight: isToday ? Font.Bold : Font.Normal
                        }

                        StyledText {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            horizontalAlignment: Text.AlignHCenter
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: Math.min(font.pixelSize, M3Tokens.type.baseline.labelSmall.size)
                            text: date.getDate()
                            font.pixelSize: isToday ? M3Tokens.type.baseline.bodyLarge.size * root.textScale : M3Tokens.type.baseline.bodyMedium.size * root.textScale
                            font.weight: isToday ? Font.Bold : Font.Normal
                            color: isToday ? M3Tokens.color.m3onPrimaryContainer : Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: Math.max(uptime.implicitHeight, M3Tokens.type.baseline.bodyMedium.size * root.textScale + 6)

            RowLayout {
                id: uptime
                anchors.centerIn: parent
                width: Math.min(parent.width, implicitWidth)
                spacing: M3Tokens.spacing.extraSmall

                MaterialSymbol {
                    text: "timelapse"
                    iconSize: M3Tokens.dp(14) * root.glyphScale
                    color: Appearance.colors.colOnSurfaceVariant
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: I18n.tr("System Uptime") + "  •  " + SystemIdentityService.uptimeCompactText
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * root.textScale
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }
        }
    }
}
