pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.services
import "../../../../commons/DateFormat.js" as DateFormat
import qs.ui.m3 as M3

Item {
    id: root

    property string edge: "top"
    property real crossSize: 42
    property real widthLimit: 0
    property color surfaceColor: Appearance.colors.colLayer0
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property bool hideDate: PersonalizationConfig.islandHideDate
    readonly property string clockFamily: Fonts.systemClock || Fonts.numeric || "sans-serif"
    readonly property bool variableClock: Fonts.bundledFamilyAvailable && root.clockFamily === Fonts.bundledFamilyName
    readonly property var horizontalClockAxes: variableClock ? safeHorizontalClockAxes(PersonalizationConfig.horizontalClockAxes) : ({})
    readonly property var verticalClockAxes: variableClock ? ({
        "wght": 900, "wdth": 85, "opsz": 24, "GRAD": 75, "ROND": 25, "slnt": 0
    }) : ({})
    readonly property real horizontalFontSize: root.boundedNumber(PersonalizationConfig.horizontalClockFontSize, 22, 16, 28)

    // Inverse primary is intended for an inverse background. Keep its hue
    // here, lifting only theme-provided ink that would disappear on the pill.
    readonly property color primaryInk: ColorUtils.ensureReadable(M3Tokens.color.m3primary, root.surfaceColor)
    readonly property color secondaryInk: ColorUtils.readableAccentInk(M3Tokens.color.m3inversePrimary, root.surfaceColor, 4.75, M3Tokens.color.m3onSurface)

    // Use the shell's minute clock. A locale or 12-hour preference change
    // must also update the live preview without waiting for the next tick.
    readonly property date now: DateTime.currentDate
    readonly property string language: I18nService.language
    readonly property bool twelveHour: UiPreferences.useTwelveHourClock
    readonly property int hour24: root.now.getHours()
    readonly property int displayHour: root.twelveHour ? ((root.hour24 + 11) % 12) + 1 : root.hour24
    readonly property int h0: Math.floor(root.displayHour / 10)
    readonly property int h1: root.displayHour % 10
    readonly property int m0: Math.floor(root.now.getMinutes() / 10)
    readonly property int m1: root.now.getMinutes() % 10
    readonly property string periodLead: root.hour24 >= 12 ? "P" : "A"
    property string dateStr: ""
    property var verticalDateParts: []
    property string _dateKey: ""

    function refreshDate() {
        const d = root.now;
        if (!isFinite(d.getTime()))
            return;
        const dateKey = d.getFullYear() + "-" + (d.getMonth() + 1) + "-" + d.getDate() + "|" + I18nService.language;
        if (dateKey !== root._dateKey) {
            root._dateKey = dateKey;
            root.dateStr = root.formatDate(d);
            root.verticalDateParts = root.sideDateParts(d);
        }
    }

    Component.onCompleted: root.refreshDate()
    onNowChanged: root.refreshDate()
    onLanguageChanged: root.refreshDate()

    Accessible.role: Accessible.StaticText
    Accessible.name: Qt.formatDateTime(root.now, root.twelveHour ? "hh:mm AP" : "HH:mm")
                     + (root.hideDate ? "" : " " + root.dateStr)

    function boundedNumber(value, fallback, minimum, maximum) {
        const numberValue = Number(value);
        if (!isFinite(numberValue))
            return fallback;

        return Math.max(minimum, Math.min(maximum, numberValue));
    }

    function safeHorizontalClockAxes(source) {
        const defaults = PersonalizationConfig.horizontalClockAxisDefaults;
        const minimums = PersonalizationConfig.horizontalClockAxisMinimums;
        const maximums = PersonalizationConfig.horizontalClockAxisMaximums;
        const result = {};
        const names = ["wght", "wdth", "opsz", "GRAD", "ROND", "slnt"];
        const values = source && typeof source === "object" ? source : {};
        for (let i = 0; i < names.length; i += 1) {
            const name = names[i];
            result[name] = root.boundedNumber(values[name], defaults[name], minimums[name], maximums[name]);
        }
        return result;
    }

    function horizontalDigitValue(id, field) {
        const defaults = PersonalizationConfig.horizontalClockDigitDefaults;
        const configured = PersonalizationConfig.horizontalClockDigits;
        const fallback = defaults[id] || {};
        const candidate = configured && configured[id] ? configured[id] : {};
        const limits = field === "x" ? [-8, 8] : field === "y" ? [-6, 6] : [-12, 12];
        return root.boundedNumber(candidate[field], fallback[field] || 0, limits[0], limits[1]);
    }

    function horizontalDigitColor(id) {
        const defaults = PersonalizationConfig.horizontalClockDigitDefaults;
        const configured = PersonalizationConfig.horizontalClockDigits;
        const fallback = defaults[id] || {};
        const candidate = configured && configured[id] ? configured[id] : fallback;
        if (candidate.colorRole === "custom" && /^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(String(candidate.customColor || "")))
            return candidate.customColor;

        const role = candidate.colorRole || fallback.colorRole;
        return role === "inversePrimary" ? root.secondaryInk : root.primaryInk;
    }

    function formatDate(date) {
        if (DateFormat.isChinese(I18nService.language))
            return String(date.getMonth() + 1).padStart(2, "0") + "月" + String(date.getDate()).padStart(2, "0") + "日" + DateFormat.shortWeekdays(I18nService.language)[date.getDay()];

        return DateFormat.compactDate(date, I18nService.language, Qt.locale(I18nService.language), "ddd dd MMM");
    }

    // Side Island uses short horizontal rows: up to three Latin letters,
    // two digits, or one Han character per row. This keeps every glyph
    // upright while preserving the existing narrow pill geometry.
    function sideDateParts(date) {
        if (DateFormat.isChinese(I18nService.language)) {
            const weekday = DateFormat.shortWeekdays(I18nService.language)[date.getDay()];
            return [String(date.getMonth() + 1).padStart(2, "0"), "月", String(date.getDate()).padStart(2, "0"), "日", weekday.slice(0, 1), weekday.slice(1, 2)];
        }
        const locale = Qt.locale(I18nService.language);
        return [date.toLocaleDateString(locale, "ddd").slice(0, 3), String(date.getDate()).padStart(2, "0"), date.toLocaleDateString(locale, "MMM").slice(0, 3)];
    }

    // Only the active orientation allocates delegates. Fit the measured
    // face inside the cross axis without feeding animated parent sizes back
    // into the island's intrinsic width/height.
    readonly property real fitScale: {
        const cross = root.vertical ? face.implicitWidth : face.implicitHeight;
        const scale = Math.min(1, Math.max(1, root.crossSize - 4) / Math.max(1, cross));
        return root.widthLimit > 0 ? Math.min(scale, root.widthLimit / Math.max(1, face.implicitWidth)) : scale;
    }
    implicitWidth: Math.ceil(face.implicitWidth * root.fitScale)
    implicitHeight: Math.ceil(face.implicitHeight * root.fitScale)

    Loader {
        id: face
        anchors.centerIn: parent
        sourceComponent: root.vertical ? verticalFace : horizontalFace
        scale: root.fitScale
    }

    FontMetrics {
        id: clockMetrics

        font.family: root.clockFamily
        font.weight: Font.Black
        font.variableAxes: root.horizontalClockAxes
        font.pixelSize: root.horizontalFontSize
        font.features: ({ "tnum": 1 })
    }

    // Glyph ink, not the font's nominal point size, determines the baseline.
    // Some fallback families have tall ascenders or non-tabular numerals.
    readonly property rect ink: clockMetrics.tightBoundingRect("0123456789:APM")
    readonly property real glyphHeight: Math.max(1, Math.ceil(root.ink.height)) + 4
    readonly property real glyphBaseline: Math.round((root.glyphHeight - root.ink.height) / 2 - root.ink.y)
    readonly property real digitWidth: {
        let widest = 0;
        for (let i = 0; i < 10; ++i)
            widest = Math.max(widest, clockMetrics.advanceWidth(String(i)));
        return Math.ceil(widest);
    }

    Component {
        id: horizontalFace

        Row {
            spacing: M3Tokens.spacing.small
            leftPadding: M3Tokens.spacing.extraSmall
            rightPadding: leftPadding

            M3.Label {
                visible: !root.hideDate
                anchors.verticalCenter: parent.verticalCenter
                role: "bodySmall"
                emphasized: true
                text: root.dateStr
                color: root.primaryInk
            }

            Rectangle {
                visible: !root.hideDate
                anchors.verticalCenter: parent.verticalCenter
                width: M3Tokens.size.divider
                height: Math.min(root.glyphHeight, M3Tokens.dp(14))
                color: M3Tokens.color.m3outline
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: M3Tokens.spacing.extraSmall

                Row {
                    anchors.verticalCenter: parent.verticalCenter

                    ClockGlyph {
                        digitId: "h0"
                        value: String(root.h0)
                    }

                    ClockGlyph {
                        digitId: "h1"
                        value: String(root.h1)
                    }
                }

                ClockGlyph {
                    digitId: "separator"
                    value: ":"
                    rolling: false
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter

                    ClockGlyph {
                        digitId: "m0"
                        value: String(root.m0)
                    }

                    ClockGlyph {
                        digitId: "m1"
                        value: String(root.m1)
                    }
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.twelveHour

                    ClockGlyph {
                        digitId: "ap"
                        value: root.periodLead
                        rolling: false
                    }

                    ClockGlyph {
                        digitId: "periodM"
                        value: "M"
                        rolling: false
                    }
                }
            }
        }
    }

    component ClockGlyph: Item {
        id: glyph

        required property string digitId
        required property string value
        property bool rolling: true
        readonly property color inkColor: root.horizontalDigitColor(glyph.digitId)
        readonly property real shiftX: root.horizontalDigitValue(glyph.digitId, "x")
        readonly property real shiftY: root.horizontalDigitValue(glyph.digitId, "y")
        readonly property real tilt: root.horizontalDigitValue(glyph.digitId, "rotation")
        readonly property real tiltInset: Math.abs(Math.sin(glyph.tilt * Math.PI / 180)) * width / 2
        property string previousValue: ""
        property string lastValue: ""
        property real progress: 1

        width: glyph.rolling ? root.digitWidth : Math.ceil(clockMetrics.advanceWidth(glyph.value))
        height: root.glyphHeight + 2 * Math.ceil(Math.abs(glyph.shiftY) + glyph.tiltInset)
        anchors.verticalCenter: parent.verticalCenter

        function settle() {
            slide.stop();
            glyph.progress = 1;
        }

        onValueChanged: {
            glyph.settle();
            glyph.previousValue = glyph.lastValue;
            glyph.lastValue = glyph.value;
            if (glyph.rolling && glyph.previousValue && M3Motion.activeFor(glyph) && !M3Motion.reducedMotion)
                slide.start();
        }
        onVisibleChanged: {
            if (!visible)
                glyph.settle();
        }

        M3.SpatialAnim {
            id: slide
            target: glyph
            property: "progress"
            from: 0
            to: 1
            speed: M3Motion.fast
            schemeOverride: "standard"
        }

        // A single transition between adjacent samples, including 9 -> 0.
        // A resting digit has neither a clip nor a strip of nine neighbours.
        Item {
            id: viewport

            width: glyph.width + M3Tokens.spacing.extraSmall
            height: root.glyphHeight
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: glyph.shiftX
            anchors.verticalCenterOffset: glyph.shiftY
            rotation: glyph.tilt
            clip: slide.running

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.glyphBaseline - baselineOffset + (1 - glyph.progress) * viewport.height
                text: glyph.value
                font: clockMetrics.font
                renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.QtRendering
                color: glyph.inkColor
                Accessible.ignored: true
            }

            Loader {
                active: slide.running
                anchors.horizontalCenter: parent.horizontalCenter
                y: -glyph.progress * viewport.height
                sourceComponent: Text {
                    y: root.glyphBaseline - baselineOffset
                    text: glyph.previousValue
                    font: clockMetrics.font
                    renderType: Fonts.renderType === Text.CurveRendering ? Text.CurveRendering : Text.QtRendering
                    color: glyph.inkColor
                    Accessible.ignored: true
                }
            }
        }
    }

    Component {
        id: verticalFace

        Column {
            spacing: M3Tokens.spacing.extraSmall

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.hideDate

                Repeater {
                    model: root.hideDate ? [] : root.verticalDateParts

                    M3.Label {
                        required property string modelData
                        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
                        role: "bodySmall"
                        emphasized: true
                        text: modelData
                        color: root.primaryInk
                    }
                }
            }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !root.hideDate
                width: M3Tokens.dp(12)
                height: M3Tokens.size.divider
                color: M3Tokens.color.m3outline
            }

            RailLabel {
                text: String(root.h0) + String(root.h1)
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: M3Tokens.spacing.extraSmall

                Repeater {
                    model: 2

                    Rectangle {
                        width: M3Tokens.dp(3)
                        height: width
                        radius: width / 2
                        color: root.secondaryInk
                    }
                }
            }

            RailLabel {
                text: String(root.m0) + String(root.m1)
            }

            RailLabel {
                visible: root.twelveHour
                role: "bodyMedium"
                text: root.periodLead + "M"
            }
        }
    }

    component RailLabel: M3.Label {
        anchors.horizontalCenter: parent.horizontalCenter
        role: "titleLarge"
        color: root.primaryInk
        font.family: root.clockFamily
        font.weight: Font.Black
        font.variableAxes: root.verticalClockAxes
        font.features: ({ "tnum": 1 })
    }
}
