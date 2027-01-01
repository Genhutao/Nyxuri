import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui
import QtQuick
import QtQuick.Layouts
import "../common"
import "../host"
import "../../../services/BarWidgetDefaults.js" as BarWidgetDefaults

// Pure weather widget content. Outer capsule chrome belongs to BarCapsule;
// no isMaterial dual layout.
MouseArea {
    id: root

    property bool hovered: false
    property color contentColor: Appearance.colors.colOnLayer1
    property bool contentColorOverridden: false
    property color iconColor: Appearance.colors.colOnLayer1
    property bool iconColorOverridden: false
    property var widgetEntry: null
    property var widgetBar: null
    readonly property var barAxes: root.widgetBar ? root.widgetBar.axes : PersonalizationConfig.barAxes
    property bool vertical: root.barAxes.position === "left" || root.barAxes.position === "right"
    readonly property real contentCross: BarScale.capsuleCross(root.widgetBar, root.widgetEntry, root.vertical)
    readonly property real iconPx: Math.min(root.contentCross, M3Tokens.dp(root.compactMode ? 14 : 16) * BarScale.iconFor(root.widgetBar, root.widgetEntry))

    readonly property bool showTemp: BarWidgetDefaults.option("weather", root.widgetEntry, "showTemp") !== false
    readonly property bool showConditionIcon: BarWidgetDefaults.option("weather", root.widgetEntry, "showConditionIcon") !== false
    readonly property bool compactMode: BarWidgetDefaults.option("weather", root.widgetEntry, "compactMode") === true
    readonly property color resolvedIconColor: root.iconColorOverridden ? root.iconColor : root.contentColor
    readonly property bool circularWhenCompact: root.showConditionIcon && !root.showTemp
    readonly property bool consumesRightClick: true

    readonly property bool hasData: WeatherService.hasValidData
    readonly property string tempText: root.hasData ? (Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + "°") : "--°"
    readonly property string iconName: root.hasData ? WeatherService.currentIconName : "cloud"

    implicitWidth: root.vertical ? Math.max(24, face.implicitWidth) : face.implicitWidth
    implicitHeight: root.vertical ? face.implicitHeight : Math.max(20, face.implicitHeight)

    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    hoverEnabled: true
    readonly property bool clickForDetails: !root.barAxes.hoverPopouts
    onEntered: root.hovered = true
    onExited: root.hovered = false
    property string weatherLeaseOwner: ""
    Component.onCompleted: {
        root.weatherLeaseOwner = WeatherService.allocateLeaseId("bar.weather");
        WeatherService.acquire(root.weatherLeaseOwner);
    }
    Component.onDestruction: WeatherService.release(root.weatherLeaseOwner)

    onClicked: mouse => {
        if (BarWidgetActions.dispatchMouse("weather", root.widgetEntry, mouse.button)) {
            mouse.accepted = true;
            return;
        }
        if (mouse.button === Qt.LeftButton && root.clickForDetails)
            weatherPopup.togglePinned();
    }

    onPressed: mouse => {
        if (mouse.button === Qt.RightButton) {
            WeatherService.refresh();
            ActionGateway.execute(["notify-send", I18n.tr("Weather"), I18n.tr("Refreshing (manually triggered)"), "-a", "Shell"], "bar.weather");
            mouse.accepted = false;
        }
    }

    // Keep both orientations on one layout. Destroying an anchored Loader
    // during an edge switch fed its transient size back into the capsule.
    GridLayout {
        id: face
        anchors.centerIn: parent
        columns: root.vertical ? 1 : 2
        columnSpacing: 5
        rowSpacing: 2

        MaterialSymbol {
            visible: root.showConditionIcon
            fill: 1
            text: root.iconName
            iconSize: root.iconPx
            color: root.resolvedIconColor
            Layout.alignment: Qt.AlignCenter
        }

        StyledText {
            visible: root.showTemp
            Layout.alignment: Qt.AlignCenter
            Layout.maximumWidth: root.vertical ? root.contentCross : Number.POSITIVE_INFINITY
            Layout.minimumWidth: 0
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.min(font.pixelSize, 9)
            font.pixelSize: root.vertical
                ? (root.compactMode ? M3Tokens.type.baseline.labelSmall.size : M3Tokens.type.baseline.bodySmall.size) * BarScale.fontFor(root.widgetBar, root.widgetEntry)
                : Math.min(BarScale.textLimit(root.contentCross, 1), (root.compactMode ? M3Tokens.type.baseline.bodySmall.size : M3Tokens.type.baseline.bodyMedium.size) * BarScale.fontFor(root.widgetBar, root.widgetEntry))
            color: root.contentColor
            text: root.tempText
        }
    }

    WeatherPopup {
        widgetEntry: root.widgetEntry
        id: weatherPopup
        widgetBar: root.widgetBar
        hoverTarget: root
        hoverActivates: !root.clickForDetails
        closeOnOutsideClick: root.clickForDetails
        onRequestClose: pinnedOpen = false
    }
}
