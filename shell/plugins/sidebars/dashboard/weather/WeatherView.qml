pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n
import "../../common"
import "WeatherChartMath.js" as WeatherChartMath
import "AirQualityMath.js" as AirQualityMath
import "WeatherViewMath.js" as WeatherViewMath

Item {
    id: root

    // A retained sidebar must not keep network refreshes alive while closed.
    // Test/preview sources supply their own model and never acquire the live service.
    property string weatherLeaseId: ""
    property bool initialized: false
    readonly property bool leaseRequested: initialized && foreground && !weatherSourceOverride
    Component.onCompleted: initialized = true
    Component.onDestruction: releaseWeather()
    onLeaseRequestedChanged: syncWeatherLease()

    function releaseWeather() {
        if (weatherLeaseId !== "") {
            WeatherService.release(weatherLeaseId);
            weatherLeaseId = "";
        }
    }

    function syncWeatherLease() {
        if (!root.leaseRequested) {
            root.releaseWeather();
        } else if (weatherLeaseId === "") {
            weatherLeaseId = WeatherService.allocateLeaseId("weather-view");
            WeatherService.acquire(weatherLeaseId);
        }
    }

    property bool foreground: false
    property bool presentationActive: false
    property bool embedded: false
    property real topChromeInset: 0
    property var weatherSourceOverride: null
    readonly property var weatherSource: weatherSourceOverride || WeatherService
    readonly property Item firstFocusItem: fixedHeader.firstFocusItem
    readonly property bool hasForecast: root.weatherSource.hasValidData !== false
    readonly property bool weatherAnimationActive: weatherBackground.animationTimerRunning
    readonly property int weatherTargetFps: weatherBackground.targetFps
    readonly property int weatherFrameInterval: weatherBackground.sceneFrameInterval
    readonly property string weatherSceneType: weatherBackground.weatherType
    readonly property int weatherSimulationFrameCount: weatherBackground.simulationFrameCount
    readonly property int weatherPaintCount: weatherBackground.paintCount
    readonly property real effectiveDpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    property int contentMargin: M3Tokens.padding.large
    property int headerHeight: M3Tokens.dp(66)
    readonly property bool lightHeaderPalette: currentIsNight()
    readonly property color dayInk: Qt.rgba(0.06, 0.11, 0.18, 1)
    readonly property color nightInk: Qt.rgba(0.98, 0.99, 1, 1)
    readonly property color headerInk: lightHeaderPalette ? nightInk : dayInk
    readonly property color headerInkMuted: Qt.alpha(headerInk, 0.86)
    readonly property color headerBackdrop: Qt.alpha(lightHeaderPalette ? dayInk : nightInk, 0.32)
    readonly property color headerErrorInk: lightHeaderPalette ? Qt.rgba(1, 0.86, 0.88, 1) : Qt.rgba(0.45, 0.07, 0.10, 1)
    readonly property real currentEpoch: Math.floor((root.foreground ? TimeService.now : Date.now()) / 1000)

    function modelCount(model) {
        return WeatherChartMath.modelCount(model);
    }

    function fmtTemp(value) {
        return WeatherChartMath.finiteNumber(value) ? Math.round(UiPreferences.weatherTemperature(value)) + "°" : "--";
    }

    function fmtTempPlain(value) {
        return WeatherChartMath.finiteNumber(value) ? Math.round(UiPreferences.weatherTemperature(value)).toString() : "--";
    }

    function fmtTime(epoch) {
        if (!epoch)
            return "--";

        return UiPreferences.shortTime(new Date(epoch * 1000));
    }

    function fmtSpeed(ms) {
        return WeatherViewMath.fmtSpeed(ms);
    }

    function fmtPercent(value) {
        return WeatherViewMath.fmtPercent(value);
    }

    function fmtDistance(meters) {
        return WeatherViewMath.fmtDistance(meters);
    }

    function currentHour() {
        return new Date(root.currentEpoch * 1000).getHours();
    }

    function updatedText() {
        if (root.weatherSource.loading)
            return I18n.tr("Refreshing");

        if (root.weatherSource.status === "fresh" || root.weatherSource.status === "partial") {
            const date = new Date(root.weatherSource.lastUpdated);
            if (!isNaN(date.getTime()))
                return I18n.tr("Updated ") + UiPreferences.shortTime(date);
            return I18n.tr("Update pending");
        }
        if (root.weatherSource.status === "stale")
            return I18n.tr("Data is old");

        if (root.weatherSource.status === "error")
            return I18n.tr("Update failed");

        return I18n.tr("Update pending");
    }

    function dayLabel(index, epoch) {
        if (index === 0)
            return I18n.tr("Today");

        if (index === 1)
            return I18n.tr("Tomorrow");

        return epoch ? Qt.formatDateTime(new Date(epoch * 1000), "ddd") : "--";
    }

    function uvLevel(value) {
        return WeatherViewMath.uvLevel(value, text => I18n.tr(text));
    }

    function uvIndexBucket(value) {
        return WeatherViewMath.uvIndexBucket(value);
    }

    function windAccent(ms) {
        return WeatherViewMath.windAccent(ms);
    }

    function directionLabel(degree) {
        return WeatherViewMath.directionLabel(degree);
    }

    function activeHalfDay() {
        const day = today();
        const hour = currentHour();
        if (hour < 5)
            return day.night || ({});

        if (hour < 17)
            return day.day || ({});

        return day.night || ({});
    }

    function precipitationValueText() {
        return WeatherViewMath.precipitationValueText(root.activeHalfDay());
    }

    function precipitationDescriptionText() {
        return WeatherViewMath.precipitationDescriptionText(root.activeHalfDay(), root.currentHour(), text => I18n.tr(text));
    }

    function humidityWaveAccent() {
        return WeatherViewMath.humidityWaveAccent();
    }

    function visibilityDescription(meters) {
        return WeatherViewMath.visibilityDescription(meters, text => I18n.tr(text));
    }

    function aqiThresholds() {
        return AirQualityMath.thresholds();
    }

    function pollutantIndex(value, thresholds) {
        return AirQualityMath.pollutantIndex(value, thresholds);
    }

    function aqiLevelIndex(value) {
        return AirQualityMath.levelIndex(value);
    }

    function aqiPalette(level) {
        return AirQualityMath.palette(level);
    }

    function aqiLevelName(level) {
        return WeatherViewMath.aqiLevelName(level, text => I18n.tr(text));
    }

    function aqiSummary() {
        const air = root.weatherSource.currentAirQuality || ({});
        const value = AirQualityMath.aqiValue(air);
        if (isNaN(value))
            return ({
                    "value": NaN,
                    "level": "--",
                    "color": "#00e59b"
                });
        const level = aqiLevelIndex(value);
        return ({
                "value": value,
                "level": aqiLevelName(level),
                "color": aqiPalette(level)
            });
    }

    function pressureValueText(value) {
        return WeatherChartMath.finiteNumber(value) ? Number(value).toLocaleString(Qt.locale(), "f", 1) : "--";
    }

    function today() {
        return modelCount(root.weatherSource.dailyForecast) > 0 ? root.weatherSource.dailyForecast.get(0) : ({});
    }

    function currentIsNight() {
        const day = today();
        const sunrise = day.sunrise || 0;
        const sunset = day.sunset || 0;
        if (sunrise > 0 && sunset > 0) {
            const now = Math.floor(root.currentEpoch);
            return now < sunrise || now >= sunset;
        }
        const current = root.weatherSource.current();
        if (current && current.isDaylight !== undefined)
            return !current.isDaylight;

        const nextHour = modelCount(root.weatherSource.hourlyForecast) > 0 ? root.weatherSource.hourlyForecast.get(0) : ({});
        if (nextHour && nextHour.isDaylight !== undefined)
            return !nextHour.isDaylight;

        const name = (root.weatherSource.currentIconName || "").toLowerCase();
        if (name.indexOf("night") >= 0 || name.indexOf("_night") >= 0)
            return true;

        if (name.indexOf("day") >= 0 || name.indexOf("_day") >= 0)
            return false;

        return false;
    }

    onForegroundChanged: {
        if (root.foreground)
            TimeService.refreshNow();
    }

    // Reserve the exact card geometry before loading. The first visit to a
    // new viewport creates its content, subsequent scrolls retain tab state.
    component ForecastLoader: Loader {
        id: forecast
        readonly property real viewportY: flick.contentY - contentColumn.y
        readonly property bool inView: y + height >= viewportY && y <= viewportY + flick.height
        readonly property bool nearby: y + height >= viewportY - 160 && y <= viewportY + flick.height + 160
        property bool visited: false
        width: contentColumn.width
        // Column positions are all zero until its first layout pass.
        active: root.presentationActive && root.hasForecast && y > 0 && flick.height > 0 && (nearby || visited)
        asynchronous: true
        onLoaded: visited = true
        onActiveChanged: {
            if (!active)
                visited = false;
        }
    }

    Rectangle {
        id: weatherPanel

        anchors.fill: parent
        radius: root.embedded ? 0 : 30
        clip: true
        color: "transparent"

        Item {
            id: weatherBackgroundClip

            anchors.fill: parent
            layer.enabled: !root.embedded

            WeatherBackground {
                id: weatherBackground

                anchors.fill: parent
                weatherCode: root.weatherSource.currentWeatherCode
                iconName: root.weatherSource.currentIconName
                windSpeedMs: root.weatherSource.currentWindSpeedMs
                windGustsMs: root.weatherSource.currentWindGustsMs
                night: root.currentIsNight()
                rainBounceY: flick.y + dailyForecastCard.y - flick.contentY
                scrollProgress: Math.max(0, Math.min(1, flick.contentY / 340))
                animate: root.presentationActive && root.hasForecast && M3Motion.detailActiveFor(weatherBackground)
            }

            layer.effect: OpacityMask {

                maskSource: Rectangle {
                    width: weatherPanel.width
                    height: weatherPanel.height
                    radius: weatherPanel.radius
                }
            }
        }

        // Preserve ink contrast as clouds and gradients move behind the header.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: fixedHeader.y + fixedHeader.height + root.contentMargin * 3
            gradient: Gradient {
                GradientStop { position: 0; color: root.headerBackdrop }
                GradientStop { position: 0.72; color: root.headerBackdrop }
                GradientStop { position: 1; color: Qt.alpha(root.headerBackdrop, 0) }
            }
        }

        WeatherHeader {
            id: fixedHeader

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: root.topChromeInset
            locationText: root.weatherSource.locationName
            status: root.weatherSource.status
            loading: root.weatherSource.loading
            updatedText: root.updatedText()
            headerInk: root.headerInk
            headerInkMuted: root.headerInkMuted
            headerErrorInk: root.headerErrorInk
            headerBackdrop: root.headerBackdrop
            headerHeight: root.headerHeight
            contentMargin: root.contentMargin
            onEditRequested: ActionGateway.requestSettingsOpen("language-region.section.region-weather-location", PersonalizationConfig.dashboardSidebarSide)
            onRefreshRequested: root.weatherSource.refresh()
        }

        ColumnLayout {
            visible: !root.hasForecast
            anchors.centerIn: flick
            width: flick.width
            spacing: M3Tokens.spacing.medium

            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                visible: flick.height > M3Tokens.dp(144)
                text: root.weatherSource.loading ? "hourglass_top" : "cloud_off"
                iconSize: M3Tokens.dp(44)
                color: root.headerInk
            }

            M3.Label {
                Layout.fillWidth: true
                role: "titleMedium"
                text: root.weatherSource.loading ? I18n.tr("Refreshing") : I18n.tr("Weather unavailable")
                color: root.headerInk
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
            }

            M3.Button {
                Layout.alignment: Qt.AlignHCenter
                visible: !root.weatherSource.loading
                variant: "tonal"
                icon: "refresh"
                text: I18n.tr("Refresh weather")
                onClicked: root.weatherSource.refresh()
            }
        }

        SidebarFlickable {
            id: flick
            visible: root.hasForecast
            refreshEnabled: root.foreground && !root.weatherSource.loading
            refreshing: root.weatherSource.loading
            onRefreshRequested: root.weatherSource.refresh()

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: fixedHeader.bottom
            anchors.bottom: parent.bottom
            anchors.topMargin: root.contentMargin
            anchors.leftMargin: root.contentMargin
            anchors.rightMargin: root.contentMargin
            anchors.bottomMargin: root.contentMargin
            maskCornerRadius: 26
            maskTopCorners: true
            maskBottomCorners: true
            contentWidth: width
            contentHeight: contentColumn.implicitHeight + 4 + flick.contentTopInset

            Column {
                id: contentColumn
                y: flick.contentTopInset

                width: flick.width
                spacing: 14 + flick.sectionExpansion

                WeatherCurrentSummary {
                    id: currentSummary

                    width: parent.width
                    weatherText: root.weatherSource.currentWeatherText
                    temperatureText: root.fmtTempPlain(root.weatherSource.currentTemperatureC)
                    feelsLikeText: I18n.tr("Feels like: ") + root.fmtTemp(root.weatherSource.currentFeelsLikeC)
                    highLowText: I18n.tr("High ") + root.fmtTemp(root.today().temperatureMaxC) + I18n.tr(" · Low ") + root.fmtTemp(root.today().temperatureMinC)
                    weatherCode: root.weatherSource.currentWeatherCode
                    iconName: root.weatherSource.currentIconName
                    night: root.currentIsNight()
                    presentationActive: root.presentationActive && root.hasForecast
                    viewportContentY: flick.contentY - contentColumn.y
                    viewportHeight: flick.height
                    detailExpansion: flick.detailExpansion
                    headerInk: root.headerInk
                }

                ForecastLoader {
                    id: dailyForecastCard
                    height: 452
                    source: "DailyForecastTrendCard.qml"
                    onLoaded: {
                        item.sourceModel = Qt.binding(() => root.weatherSource.dailyTrendForecast);
                        item.normalsSource = Qt.binding(() => root.weatherSource);
                        item.foreground = Qt.binding(() => root.presentationActive && dailyForecastCard.inView);
                    }
                }

                ForecastLoader {
                    id: hourlyForecastCard
                    height: 340
                    source: "HourlyForecastTrendCard.qml"
                    onLoaded: {
                        item.sourceModel = Qt.binding(() => root.weatherSource.hourlyForecast);
                        item.normalsSource = Qt.binding(() => root.weatherSource);
                        item.foreground = Qt.binding(() => root.presentationActive && hourlyForecastCard.inView);
                    }
                }

                ForecastLoader {
                    id: detailsLoader
                    readonly property var gridSpec: WeatherViewMath.detailsLayout(width, M3Tokens.scaledSize(174), contentColumn.spacing)
                    height: gridSpec.height
                    sourceComponent: WeatherDetailsGrid {
                        columns: detailsLoader.gridSpec.columns
                        cardSize: detailsLoader.gridSpec.card
                        contentTop: detailsLoader.y
                        weatherSource: root.weatherSource
                        today: root.today()
                        currentEpoch: root.currentEpoch
                        presentationActive: root.presentationActive
                        viewportContentY: detailsLoader.viewportY
                        viewportHeight: flick.height
                        sectionExpansion: flick.sectionExpansion
                        precipitationValue: root.precipitationValueText()
                        precipitationDescription: root.precipitationDescriptionText()
                        windValue: root.fmtSpeed(root.weatherSource.currentWindSpeedMs)
                        windDetail: I18n.tr("Gusts ") + root.fmtSpeed(root.weatherSource.currentWindGustsMs) + " · " + root.directionLabel(root.weatherSource.currentWindDirection)
                        windAccent: root.windAccent(root.weatherSource.currentWindSpeedMs)
                        aqiSummary: root.aqiSummary()
                        humidityText: root.fmtPercent(root.weatherSource.currentRelativeHumidity)
                        dewPointText: root.fmtTemp(root.weatherSource.currentDewPointC)
                        humidityAccent: root.humidityWaveAccent()
                        uvLevelText: root.uvLevel(root.weatherSource.currentUvIndex)
                        uvBucket: root.uvIndexBucket(root.weatherSource.currentUvIndex)
                        pressureText: root.pressureValueText(root.weatherSource.currentPressureHpa)
                        sunRiseText: root.fmtTime(root.today().sunrise)
                        sunSetText: root.fmtTime(root.today().sunset)
                        moonRiseText: root.fmtTime(root.today().moonrise)
                        moonSetText: root.fmtTime(root.today().moonset)
                    }
                }

                Item {
                    width: 1
                    height: 26
                }
            }
        }
    }

    // Keep the one-pixel outline outside the OpacityMask texture. Rendering it
    // into the masked layer made the already antialiased stroke pass through a
    // second alpha resampling step, which softened the stable rounded edge.
    Rectangle {
        anchors.fill: weatherPanel
        visible: !root.embedded
        color: "transparent"
        radius: weatherPanel.radius
        border.width: 1 / root.effectiveDpr
        border.color: Qt.rgba(Appearance.colors.colOutlineVariant.r, Appearance.colors.colOutlineVariant.g, Appearance.colors.colOutlineVariant.b, 0.34)
    }
}
