pragma ComponentBehavior: Bound
import qs.commons
import qs.services
import qs.ui
import QtQuick
import QtQuick.Layouts
import "../common"
import "../host"
import "../../../commons/DateFormat.js" as DateFormat
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Pure clock widget content. Capsule background, padding, and StateLayer
// hover live on BarCapsule.
Item {
    id: root

    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes

    readonly property string clockStyle: String(BarWidgetDefaults.option("clock", root.widgetEntry, "style") || "plain")
    readonly property string customFormat: String(BarWidgetDefaults.option("clock", root.widgetEntry, "format") || "")
    readonly property bool showTime: BarWidgetDefaults.option("clock", root.widgetEntry, "showTime") !== false
    readonly property string timeFormat: String(BarWidgetDefaults.option("clock", root.widgetEntry, "timeFormat") || "")
    readonly property bool showDate: BarWidgetDefaults.option("clock", root.widgetEntry, "showDate") !== false
    readonly property string dateFormat: String(BarWidgetDefaults.option("clock", root.widgetEntry, "dateFormat") || "")
    readonly property string customFont: String(BarWidgetDefaults.option("clock", root.widgetEntry, "customFont") || "")
    readonly property bool usePrimaryColor: BarWidgetDefaults.option("clock", root.widgetEntry, "usePrimaryColor") === true

    readonly property bool hasSecondsFormat: /s/.test(root.customFormat) || /s/.test(root.timeFormat)
    property var secondDate: new Date()
    readonly property var today: root.hasSecondsFormat ? root.secondDate : DateTime.currentDate
    readonly property string formattedCustom: root.customFormat !== "" ? Qt.formatDateTime(root.today, root.customFormat.replace(/\\n/g, "\n")) : ""
    readonly property string language: I18nService.language
    readonly property var dateLocale: Qt.locale(root.language)
    readonly property string longDate: root.dateFormat !== "" ? Qt.formatDateTime(root.today, root.dateFormat)
        : DateFormat.compactDate(root.today, root.language, root.dateLocale, "dddd, dd/MM")
    readonly property string railWeekday: DateFormat.isChinese(root.language)
        ? DateFormat.shortWeekdays(root.language)[root.today.getDay()] : root.today.toLocaleDateString(root.dateLocale, "ddd")
    readonly property string dateTimeString: root.timeFormat !== "" ? Qt.formatDateTime(root.today, root.timeFormat) : (DateTime.time ?? "")
    readonly property color effectiveContentColor: root.usePrimaryColor && !root.contentColorOverridden ? Appearance.colors.colPrimary : root.contentColor

    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property real customRadius: root.widgetEntry && root.widgetEntry.overrides && root.widgetEntry.overrides.radius !== undefined ? Number(root.widgetEntry.overrides.radius) : -1

    Timer {
        id: clockTicker
        interval: 1000
        running: root.hasSecondsFormat && BarMotion.presented(root)
        triggeredOnStart: true
        repeat: true
        onTriggered: root.secondDate = new Date()
    }

    Component.onDestruction: clockTicker.stop()

    // Vertical rail clock math.
    readonly property list<string> railTimeParts: root.dateTimeString.split(/[: ]/)
    readonly property string railAmPm: root.railTimeParts.find(part => /^(am|pm)$/i.test(part)) ?? ""
    readonly property string railHour: root.railTimeParts[0] ?? ""
    readonly property string railMinute: root.railTimeParts[1] ?? ""
    readonly property real railBaseSize: M3Tokens.type.baseline.titleLarge.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
    readonly property real railAvailableWidth: BarScale.capsuleCross(root.widgetBar, root.widgetEntry, true)

    function railFitScale(hourWidth, minuteWidth) {
        return Math.min(1, root.railAvailableWidth / Math.max(hourWidth, minuteWidth, 1));
    }

    function railLineScale(text, metricWidth, widest) {
        if (text === "11")
            return 1.15;
        return Math.min(1.05, widest / Math.max(metricWidth, 1));
    }

    readonly property bool hasRightAction: String(BarWidgetDefaults.option("clock", root.widgetEntry, "rightClickAction") || "none") !== "none"
    readonly property bool consumesRightClick: root.hasRightAction

    implicitWidth: root.vertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : horizRow.implicitWidth
    implicitHeight: root.vertical ? railFace.implicitHeight : Math.max(20, horizRow.implicitHeight)

    // Vertical stacked clock face.
    Column {
        id: railFace
        visible: root.vertical
        anchors.centerIn: parent
        spacing: 2

        readonly property string railFontFamily: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)

        TextMetrics {
            id: hourMetrics
            font.pixelSize: root.railBaseSize
            font.family: railFace.railFontFamily
            font.weight: Font.DemiBold
            text: root.railHour
        }

        TextMetrics {
            id: minMetrics
            font.pixelSize: root.railBaseSize
            font.family: railFace.railFontFamily
            font.weight: Font.DemiBold
            text: root.railMinute
        }

        readonly property real fitScale: root.railFitScale(hourMetrics.width, minMetrics.width)
        readonly property real widestMetric: Math.max(hourMetrics.width, minMetrics.width)

        component RailLabel: StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.railAvailableWidth
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.min(font.pixelSize, 9)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: railFace.railFontFamily
            color: root.effectiveContentColor
        }

        RailLabel {
            visible: root.showDate
            font.pixelSize: M3Tokens.type.baseline.labelSmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
            opacity: 0.72
            text: root.railWeekday
        }

        RailLabel {
            visible: root.showDate
            font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
            font.weight: Font.DemiBold
            text: Qt.formatDateTime(root.today, "d")
        }

        Rectangle {
            visible: root.showDate && root.showTime
            anchors.horizontalCenter: parent.horizontalCenter
            width: 14
            height: 1
            color: root.effectiveContentColor
            opacity: 0.25
        }

        RailLabel {
            visible: root.showTime
            font.pixelSize: root.railBaseSize * railFace.fitScale * root.railLineScale(root.railHour, hourMetrics.width, railFace.widestMetric)
            font.weight: Font.DemiBold
            font.features: ({
                    tnum: 1
                })
            text: root.railHour
        }

        RailLabel {
            visible: root.showTime
            font.pixelSize: root.railBaseSize * railFace.fitScale * root.railLineScale(root.railMinute, minMetrics.width, railFace.widestMetric)
            font.weight: Font.DemiBold
            font.features: ({
                    tnum: 1
                })
            text: root.railMinute
        }

        RailLabel {
            visible: root.showTime && root.railAmPm !== ""
            font.pixelSize: M3Tokens.type.baseline.labelSmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry)
            opacity: 0.72
            text: root.railAmPm.toUpperCase()
        }
    }

    // Unified horizontal clock row (plain custom/date+time OR end4 accentPill).
    RowLayout {
        id: horizRow
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: 6

        readonly property var timeParts: root.dateTimeString.split(/[: ]/)
        readonly property string ampm: timeParts.find(part => /^(am|pm)$/i.test(part)) ?? ""
        readonly property string bareTime: timeParts.filter(part => !/^(am|pm)$/i.test(part)).join(":")
        readonly property string family: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
        readonly property int weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
        readonly property real textHeight: BarScale.capsuleCross(root.widgetBar, root.widgetEntry, false)
            - (root.customFormat === "" && root.clockStyle === "accentPill" ? 4 : 0)
        readonly property int lines: root.formattedCustom.split("\n").length
        readonly property real fontPx: Math.min(BarScale.textLimit(textHeight, lines), M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.widgetBar, root.widgetEntry))

        // Custom Qt.formatDateTime template branch (supports \n multiline).
        StyledText {
            visible: root.customFormat !== ""
            Layout.alignment: Qt.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: horizRow.fontPx
            textFormat: Text.PlainText
            font.family: horizRow.family
            font.weight: horizRow.weight
            font.features: ({
                    tnum: 1
                })
            color: root.effectiveContentColor
            text: root.formattedCustom
        }

        // Plain composed date + time branch.
        StyledText {
            visible: root.customFormat === "" && root.clockStyle !== "accentPill"
            Layout.alignment: Qt.AlignVCenter
            font.pixelSize: horizRow.fontPx
            textFormat: Text.PlainText
            font.family: horizRow.family
            font.weight: horizRow.weight
            font.features: ({
                    tnum: 1
                })
            color: root.effectiveContentColor
            text: {
                const d = root.showDate ? root.longDate : "";
                const t = root.showTime ? root.dateTimeString : "";
                if (d && t)
                    return d + "  " + t;
                return d || t;
            }
        }

        // end4 accentPill composed branch (date + primary pill time + optional AM/PM badge).
        StyledText {
            visible: root.customFormat === "" && root.clockStyle === "accentPill" && root.showDate
            Layout.alignment: Qt.AlignVCenter
            font.pixelSize: horizRow.fontPx
            textFormat: Text.PlainText
            font.family: horizRow.family
            font.weight: horizRow.weight
            color: root.effectiveContentColor
            text: root.longDate
        }

        Rectangle {
            visible: root.customFormat === "" && root.clockStyle === "accentPill" && root.showTime
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: accentTimeLabel.implicitWidth + 10
            implicitHeight: Math.max(18, accentTimeLabel.implicitHeight + 4)
            color: Appearance.colors.colPrimary
            radius: root.customRadius >= 0 ? root.customRadius : Math.min(height / 2, Appearance.rounding.small)

            StyledText {
                id: accentTimeLabel
                anchors.centerIn: parent
                font.pixelSize: horizRow.fontPx
                textFormat: Text.PlainText
                font.family: horizRow.family
                font.weight: horizRow.weight
                font.features: ({
                        tnum: 1
                    })
                color: Appearance.colors.colOnPrimary
                text: horizRow.bareTime
            }
        }

        Rectangle {
            visible: root.customFormat === "" && root.clockStyle === "accentPill" && root.showTime && horizRow.ampm !== ""
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: accentAmpmLabel.implicitWidth + 8
            implicitHeight: Math.max(18, accentAmpmLabel.implicitHeight + 4)
            color: M3Tokens.color.m3tertiaryContainer
            radius: root.customRadius >= 0 ? root.customRadius : Math.min(height / 2, Appearance.rounding.small)

            StyledText {
                id: accentAmpmLabel
                anchors.centerIn: parent
                font.pixelSize: horizRow.fontPx * 0.9
                textFormat: Text.PlainText
                font.family: horizRow.family
                font.weight: horizRow.weight
                color: M3Tokens.color.m3onTertiaryContainer
                text: horizRow.ampm.toUpperCase()
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: root.hasRightAction ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : (Qt.LeftButton | Qt.MiddleButton)
        readonly property bool clickForDetails: !root.barAxes.hoverPopouts
        onClicked: mouse => {
            if (mouse.button !== Qt.LeftButton && mouse.button !== Qt.MiddleButton && mouse.button !== Qt.RightButton)
                return;
            if (BarWidgetActions.dispatchMouse("clock", root.widgetEntry, mouse.button))
                return;
            if (mouse.button === Qt.LeftButton && mouseArea.clickForDetails)
                clockPopup.togglePinned();
        }

        ClockWidgetPopup {
            widgetEntry: root.widgetEntry
            id: clockPopup
            widgetBar: root.widgetBar
            hoverTarget: mouseArea
            hoverActivates: !mouseArea.clickForDetails
            closeOnOutsideClick: mouseArea.clickForDetails
            onRequestClose: pinnedOpen = false
            today: root.today
        }
    }
}
