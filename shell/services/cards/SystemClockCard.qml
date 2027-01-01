import "../../commons/DateFormat.js" as DateFormat
import QtQuick
import QtQuick.Effects
import qs.commons
import qs.services
import qs.commons.i18n

Item {
    id: root

    property bool active: true
    property date currentTime: new Date()
    readonly property int hour24: currentTime.getHours()
    readonly property int hour12: ((hour24 + 11) % 12) + 1
    readonly property string hourText: String(UiPreferences.useTwelveHourClock ? hour12 : hour24).padStart(2, "0")
    readonly property string minuteText: String(currentTime.getMinutes()).padStart(2, "0")
    readonly property string periodText: hour24 >= 12 ? "PM" : "AM"
    readonly property string clockFamily: Fonts.systemClock
    readonly property var clockAxes: Fonts.bundledFamilyAvailable ? ({
            "ROND": 25,
            "wdth": 30
        }) : ({})
    readonly property var dayNames: [I18n.tr("Sunday"), I18n.tr("Monday"), I18n.tr("Tuesday"), I18n.tr("Wednesday"), I18n.tr("Thursday"), I18n.tr("Friday"), I18n.tr("Saturday")]
    readonly property var monthNames: [I18n.tr("January"), I18n.tr("February"), I18n.tr("March"), I18n.tr("April"), I18n.tr("May"), I18n.tr("June"), I18n.tr("July"), I18n.tr("August"), I18n.tr("September"), I18n.tr("October"), I18n.tr("November"), I18n.tr("December")]
    readonly property string dateText: I18nService.language.startsWith("zh") ? DateFormat.compactDate(currentTime, I18nService.language, Qt.locale(), "") : dayNames[currentTime.getDay()] + " · " + String(currentTime.getDate()).padStart(2, "0") + " " + monthNames[currentTime.getMonth()]

    function topOffset(metrics) {
        return Math.max(0, Math.min(metrics.boundingRect.height, metrics.tightBoundingRect.y - metrics.boundingRect.y));
    }

    Accessible.name: spatialFace.item ? spatialFace.item.accessibleText
        : hourText + ":" + minuteText + (UiPreferences.useTwelveHourClock ? " " + periodText : "") + "，" + dateText

    Timer {
        id: clockTicker

        interval: 1000
        repeat: true
        // Cookie owns a second hand. Spatial shares the Shell minute clock.
        running: root.active && !cookieClock.active && UiPreferences.sidebarClockStyle !== "spatial"
        triggeredOnStart: true
        onTriggered: root.currentTime = new Date()
    }

    Connections {
        target: cookieClock
        function onCurrentTimeChanged() {
            if (cookieClock.active)
                root.currentTime = cookieClock.currentTime;
        }
    }

    // Service-tier teardown (LIFE002): stop the ticker explicitly so a
    // destruction in flight never fires one last async tick.
    Component.onDestruction: clockTicker.stop()

    SidebarCookieClock {
        id: cookieClock

        anchors.fill: parent
        visible: UiPreferences.sidebarClockStyle === "cookie"
        active: root.active && visible
    }

    Loader {
        id: spatialFace

        anchors.fill: parent
        active: root.active && root.visible && UiPreferences.sidebarClockStyle === "spatial"
        sourceComponent: SpatialClockFace {}
    }

    Item {
        id: clockFace

        readonly property real hourSize: Math.min(284, height * 1.06, width * 0.88)
        readonly property real minuteSize: UiPreferences.useTwelveHourClock ? Math.min(164, hourSize * 0.61) : hourSize

        readonly property real periodSize: Math.min(M3Tokens.scaledSize(26), Math.max(18, height * 0.12))
        readonly property real dateSize: Math.min(M3Tokens.scaledSize(32), Math.max(18, height * 0.115))

        visible: UiPreferences.sidebarClockStyle === "digital"

        anchors {
            fill: parent
            margins: Appearance.spacing.small
        }

        Item {
            id: fullClockComposition

            anchors.centerIn: parent
            width: clockFace.width
            height: glyphGroup.height * glyphGroup.scale + M3Tokens.spacing.small + dateLabel.height
            layer.enabled: clockFace.visible && GraphicsInfo.api !== GraphicsInfo.Software

            Item {
                id: glyphGroup

                readonly property real equalColumnWidth: Math.max(hourMetrics.tightBoundingRect.width, minuteMetrics.tightBoundingRect.width)

                width: UiPreferences.useTwelveHourClock ? hourMetrics.tightBoundingRect.width + Appearance.spacing.medium + Math.max(minuteMetrics.tightBoundingRect.width, periodPill.width) : glyphGroup.equalColumnWidth * 2 + Appearance.spacing.medium
                height: Math.max(hourMetrics.tightBoundingRect.height, minuteColumn.height)
                // The fallback font can be much wider than the bundled variable face.
                transformOrigin: Item.Top
                scale: Math.max(0, Math.min(1, clockFace.width / Math.max(1, width),
                    (clockFace.height - dateLabel.height - M3Tokens.spacing.small) / Math.max(1, height)))

                anchors {
                    top: parent.top
                    horizontalCenter: parent.horizontalCenter
                }

                Text {
                    id: hours

                    x: (UiPreferences.useTwelveHourClock ? 0 : (glyphGroup.equalColumnWidth - hourMetrics.tightBoundingRect.width) / 2)
                        - hourMetrics.tightBoundingRect.x
                    y: (parent.height - hourMetrics.tightBoundingRect.height) / 2 - root.topOffset(hourMetrics)
                    text: root.hourText
                    color: Appearance.colors.colPrimary
                    renderType: Fonts.renderType
                    horizontalAlignment: Text.AlignHCenter

                    font {
                        hintingPreference: Fonts.hintingPreference
                        family: root.clockFamily
                        pixelSize: clockFace.hourSize
                        weight: Font.Medium
                        variableAxes: root.clockAxes
                    }
                }

                TextMetrics {
                    id: hourMetrics

                    text: hours.text
                    font: hours.font
                }

                Item {
                    id: minuteColumn

                    width: Math.max(UiPreferences.useTwelveHourClock ? minuteMetrics.tightBoundingRect.width : glyphGroup.equalColumnWidth, UiPreferences.useTwelveHourClock ? periodPill.width : 0)
                    height: minuteMetrics.tightBoundingRect.height + (UiPreferences.useTwelveHourClock ? periodPill.height + Appearance.spacing.small : 0)

                    anchors {
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }

                    Text {
                        id: minutes

                        x: (parent.width - minuteMetrics.tightBoundingRect.width) / 2 - minuteMetrics.tightBoundingRect.x
                        y: -root.topOffset(minuteMetrics)
                        text: root.minuteText
                        color: Appearance.colors.colSecondary
                        renderType: Fonts.renderType
                        horizontalAlignment: Text.AlignHCenter

                        font {
                            hintingPreference: Fonts.hintingPreference
                            family: root.clockFamily
                            pixelSize: clockFace.minuteSize
                            weight: Font.Medium
                            variableAxes: root.clockAxes
                        }
                    }

                    TextMetrics {
                        id: minuteMetrics

                        text: minutes.text
                        font: minutes.font
                    }

                    Rectangle {
                        id: periodPill

                        visible: UiPreferences.useTwelveHourClock
                        width: periodLabel.implicitWidth + Appearance.spacing.medium
                        height: periodLabel.implicitHeight + Appearance.spacing.small
                        radius: Appearance.rounding.small
                        color: BlurService.solidBackgroundColor(Appearance.colors.colSecondaryContainer)

                        anchors {
                            horizontalCenter: parent.horizontalCenter
                            bottom: parent.bottom
                        }

                        Text {
                            id: periodLabel

                            anchors.centerIn: parent
                            text: root.periodText
                            color: Appearance.colors.colOnSecondaryContainer
                            renderType: Fonts.renderType

                            font {
                                hintingPreference: Fonts.hintingPreference
                                family: root.clockFamily
                                pixelSize: clockFace.periodSize
                                weight: Font.DemiBold
                                variableAxes: root.clockAxes
                            }
                        }
                    }
                }
            }

            Text {
                id: dateLabel

                width: parent.width
                height: Math.ceil(clockFace.dateSize * 1.3)
                fontSizeMode: Text.Fit
                minimumPixelSize: 10
                text: root.dateText
                color: Appearance.colors.colOnSurface
                renderType: Fonts.renderType
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight

                anchors {
                    bottom: parent.bottom
                    horizontalCenter: parent.horizontalCenter
                }

                font {
                    hintingPreference: Fonts.hintingPreference
                    family: root.clockFamily
                    pixelSize: clockFace.dateSize
                    weight: Font.DemiBold
                    letterSpacing: Math.min(1.4, parent.width / 220)
                    variableAxes: root.clockAxes
                }
            }

            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Appearance.applyAlpha(Appearance.colors.colShadow, 0.4)
                shadowBlur: 0.8
                shadowVerticalOffset: 4
                shadowHorizontalOffset: 0
                autoPaddingEnabled: true
            }
        }
    }
}
