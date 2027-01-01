import QtQuick
import QtQuick.Effects
import M3Shapes
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n

Item {
    id: root

    property string weatherLeaseId: ""
    Component.onCompleted: {
        weatherLeaseId = WeatherService.allocateLeaseId("system-weather-card");
        WeatherService.acquire(weatherLeaseId);
    }
    Component.onDestruction: {
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
    }

    readonly property bool dataAvailable: WeatherService.hasValidData
    readonly property string temperature: root.dataAvailable && isFinite(Number(WeatherService.currentTemperatureC)) ? Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + "°" : "--°"
    readonly property string weatherIcon: root.dataAvailable && String(WeatherService.currentIconName || "").length > 0 ? WeatherService.currentIconName : "cloud"

    implicitWidth: M3Tokens.dp(200)
    implicitHeight: implicitWidth
    Accessible.name: I18n.tr("Weather,") + root.temperature + "，" + (root.dataAvailable ? WeatherService.currentWeatherText : I18n.tr("Weather unavailable"))

    MaterialShape {
        id: backgroundShape

        anchors.centerIn: parent
        width: Math.max(1, Math.min(root.width, root.height, root.implicitWidth))
        height: width
        shape: MaterialShape.Pill
        color: Appearance.colors.colPrimaryContainer
        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software

        Text {
            width: parent.width * 0.72
            height: parent.height * 0.4
            fontSizeMode: Text.Fit
            minimumPixelSize: 10
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            text: root.temperature
            color: Appearance.colors.colOnPrimaryContainer
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference

            anchors {
                top: parent.top
                right: parent.right
                topMargin: parent.height * 0.1
                rightMargin: parent.width * 0.15
            }

            font {
                family: Fonts.expressive
                pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.displayLarge.size)
                weight: Font.Medium
            }
        }

        MaterialSymbol {
            text: root.weatherIcon
            iconSize: Math.min(M3Tokens.dp(80), parent.height * 0.38)
            color: Appearance.colors.colOnPrimaryContainer

            anchors {
                left: parent.left
                bottom: parent.bottom
                leftMargin: parent.width * 0.16
                bottomMargin: parent.height * 0.11
            }
        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Appearance.colors.colShadow
            shadowBlur: 0.8
            shadowVerticalOffset: 4
            shadowHorizontalOffset: 0
            autoPaddingEnabled: true
        }
    }
}
