import QtQuick

Grid {
    id: root

    property var weatherSource
    property var today: ({})
    property real currentEpoch: 0
    property bool presentationActive: false
    property real viewportContentY: 0
    property real viewportHeight: 0
    property real sectionExpansion: 0
    property string precipitationValue: "--"
    property string precipitationDescription: ""
    property string windValue: "--"
    property string windDetail: ""
    property color windAccent: "#4d8d7b"
    property var aqiSummary: ({
            "value": NaN,
            "level": "--",
            "color": "#00e59b"
        })
    property string humidityText: "--"
    property string dewPointText: "--"
    property color humidityAccent: "#625985"
    property string uvLevelText: "--"
    property int uvBucket: -1
    property string pressureText: "--"
    property string sunRiseText: "--"
    property string sunSetText: "--"
    property string moonRiseText: "--"
    property string moonSetText: "--"

    property real contentTop: 0
    property real cardSize: 0
    columnSpacing: 10
    rowSpacing: 14 + root.sectionExpansion

    WeatherRevealCard {
        id: precipitationReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: 0

        WeatherPrecipitationCard {
            anchors.fill: parent
            valueText: root.precipitationValue
            descriptionText: root.precipitationDescription
            animationEnabled: true
            animationActive: precipitationReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: windReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: root.columns > 1 ? 1 : 0

        WeatherWindCard {
            anchors.fill: parent
            directionDegrees: root.weatherSource.currentWindDirection
            valueText: root.windValue
            detailText: root.windDetail
            accent: root.windAccent
            animationEnabled: true
            animationActive: windReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: aqiReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: 0

        WeatherAqiCard {
            anchors.fill: parent
            aqiValue: root.aqiSummary.value
            levelText: root.aqiSummary.level
            accent: root.aqiSummary.color
            animationEnabled: true
            animationActive: aqiReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: humidityReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: root.columns > 1 ? 1 : 0

        WeatherHumidityCard {
            anchors.fill: parent
            humidityValue: root.weatherSource.currentRelativeHumidity
            humidityText: root.humidityText
            dewPointText: root.dewPointText
            accent: root.humidityAccent
            animationEnabled: true
            animationActive: humidityReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: uvReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: 0

        WeatherUvCard {
            anchors.fill: parent
            value: root.weatherSource.currentUvIndex
            level: root.uvLevelText
            activeIndex: root.uvBucket
            animationEnabled: true
            animationActive: uvReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: visibilityReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: root.columns > 1 ? 1 : 0

        WeatherVisibilityCard {
            anchors.fill: parent
            visibilityMeters: root.weatherSource.currentVisibilityM
            animationEnabled: true
            animationActive: visibilityReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: pressureReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: 0

        WeatherPressureCard {
            anchors.fill: parent
            pressureValue: root.weatherSource.currentPressureHpa
            valueText: root.pressureText
            unitText: "hPa"
            animationEnabled: true
            animationActive: pressureReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: sunReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: root.columns > 1 ? 1 : 0

        WeatherAstroCard {
            anchors.fill: parent
            moon: false
            riseText: root.sunRiseText
            setText: root.sunSetText
            riseEpoch: root.today.sunrise || 0
            setEpoch: root.today.sunset || 0
            currentEpoch: root.currentEpoch
            animationEnabled: true
            animationActive: sunReveal.contentAnimationActive
        }
    }

    WeatherRevealCard {
        id: moonReveal

        width: root.cardSize
        height: width
        contentTop: root.contentTop + y
        viewportContentY: root.viewportContentY
        viewportHeight: root.viewportHeight
        activationEnabled: root.presentationActive
        staggerIndex: 0

        WeatherAstroCard {
            anchors.fill: parent
            moon: true
            riseText: root.moonRiseText
            setText: root.moonSetText
            riseEpoch: root.today.moonrise || 0
            setEpoch: root.today.moonset || 0
            currentEpoch: root.currentEpoch
            phaseAngle: root.today.moonPhaseAngle || 0
            animationEnabled: true
            animationActive: moonReveal.contentAnimationActive
        }
    }
}
