pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.services
import qs.commons.i18n
import qs.ui.m3 as M3

Item {
    id: root

    property bool active: true
    property string weatherLeaseId: ""
    Component.onCompleted: {
        root.syncWeatherLease();
    }
    Component.onDestruction: {
        if (weatherLeaseId !== "")
            WeatherService.release(weatherLeaseId);
    }
    function syncWeatherLease() {
        if (root.active && weatherLeaseId === "") {
            weatherLeaseId = WeatherService.allocateLeaseId("lock-status");
            WeatherService.acquire(weatherLeaseId);
        } else if (!root.active && weatherLeaseId !== "") {
            WeatherService.release(weatherLeaseId);
            weatherLeaseId = "";
        }
    }
    onActiveChanged: root.syncWeatherLease()

    readonly property var player: MediaService.active
    readonly property string title: player && player.trackTitle ? player.trackTitle : I18n.tr("No media")
    readonly property real batteryPercent: Math.max(0, Math.min(100, PowerService.percentage * 100))
    readonly property string networkIcon: NetworkService.wifiMaterialSymbol
    readonly property real availableWidth: Math.max(0, parent ? parent.width - 2 * anchors.margins : 0)
    readonly property real rowHeight: Math.max(M3Tokens.size.controlS, M3Tokens.scaledSize(M3Tokens.type.baseline.bodyLarge.lineHeight))
    readonly property bool showWeather: root.availableWidth >= M3Tokens.dp(410)
    readonly property bool showFullControls: root.availableWidth >= M3Tokens.dp(368)
    readonly property bool showNumbers: root.availableWidth >= M3Tokens.dp(270)

    implicitWidth: statusRow.implicitWidth
    implicitHeight: rowHeight

    Row {
        id: statusRow
        spacing: M3Tokens.spacing.small
        height: root.rowHeight

        Row {
            id: transport
            spacing: M3Tokens.spacing.small
            anchors.verticalCenter: parent.verticalCenter
            visible: root.availableWidth >= M3Tokens.dp(176)
            MediaButton {
                visible: root.showFullControls
                icon: "skip_previous"
                accessibleName: I18n.tr("Previous track")
                enabled: !!root.player && root.player.canGoPrevious
                onClicked: root.player.previous()
            }
            MediaButton {
                icon: root.player && root.player.isPlaying ? "pause" : "play_arrow"
                accessibleName: root.player && root.player.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                enabled: !!root.player && root.player.canTogglePlaying
                onClicked: root.player.togglePlaying()
            }
            MediaButton {
                visible: root.showFullControls
                icon: "skip_next"
                accessibleName: I18n.tr("Next track")
                enabled: !!root.player && root.player.canGoNext
                onClicked: root.player.next()
            }
        }

        Item {
            id: titleViewport
            readonly property real freeSpace: root.availableWidth - indicators.implicitWidth
                - transport.implicitWidth - 2 * statusRow.spacing
            width: Math.max(0, Math.min(M3Tokens.dp(220), freeSpace))
            height: root.rowHeight
            visible: root.showFullControls && width >= M3Tokens.dp(48)
            clip: true
            readonly property real overflow: Math.max(0, titleText.implicitWidth - width)
            readonly property bool scrollable: root.active && M3Motion.travelEnabled
                && M3Motion.detailActiveFor(titleViewport) && overflow > 0 && !!root.player
            onOverflowChanged: restartScroll()
            onScrollableChanged: restartScroll()
            function restartScroll() {
                titleScroll.stop();
                titleText.x = 0;
                if (scrollable)
                    titleScroll.start();
            }
            HoverHandler {
                onHoveredChanged: if (hovered && !titleScroll.running) titleViewport.restartScroll()
            }
            M3.Label {
                id: titleText
                anchors.verticalCenter: parent.verticalCenter
                width: titleScroll.running ? implicitWidth : titleViewport.width
                renderType: titleScroll.running && Fonts.renderType !== Text.CurveRendering ? Text.QtRendering : Fonts.renderType
                text: root.title
                textFormat: Text.PlainText
                role: "bodyLarge"
                elide: titleScroll.running ? Text.ElideNone : Text.ElideRight
                color: M3Tokens.color.m3onWallpaper
                onTextChanged: Qt.callLater(titleViewport.restartScroll)
            }

            // One traversal per new title. Leave the elided first line still
            // afterwards. Hover can request a second pass.
            SequentialAnimation {
                id: titleScroll
                PauseAnimation { duration: M3Motion.scaledDuration(M3Motion.marqueeHoldDuration) }
                M3.EffectsAnim {
                    target: titleText
                    property: "x"
                    to: -titleViewport.overflow
                    duration: M3Motion.scaledDuration(Math.max(M3Motion.marqueeHoldDuration,
                        titleViewport.overflow * M3Motion.marqueeMsPerDp / M3Tokens.densityScale))
                    easing.type: Easing.Linear
                }
                PauseAnimation { duration: M3Motion.scaledDuration(M3Motion.marqueeHoldDuration) }
                M3.EffectsAnim {
                    speed: M3Motion.slow
                    target: titleText
                    property: "x"
                    to: 0
                }
            }
        }

        Row {
            id: indicators
            spacing: M3Tokens.spacing.small
            height: root.rowHeight

            Row {
                visible: root.showWeather
                spacing: M3Tokens.spacing.extraSmall
                StatusIcon {
                    symbol: WeatherService.hasValidData ? WeatherService.currentIconName || "cloud" : "cloud_off"
                    description: WeatherService.hasValidData ? WeatherService.currentWeatherText : I18n.tr("Weather unavailable")
                }
                StatusValue {
                    text: WeatherService.hasValidData ? Math.round(UiPreferences.weatherTemperature(WeatherService.currentTemperatureC)) + UiPreferences.weatherTemperatureSymbol() : "—"
                }
            }
            StatusIcon {
                visible: root.availableWidth >= M3Tokens.dp(130)
                symbol: root.networkIcon
                active: NetworkService.connected
                description: !NetworkService.available ? I18n.tr("Network unavailable") : NetworkService.connected ? NetworkService.activeConnection || I18n.tr("Connected") : I18n.tr("Disconnected")
            }
            StatusIcon {
                visible: KeyboardIndicators.available
                symbol: "keyboard_capslock"
                active: KeyboardIndicators.available && KeyboardIndicators.capsLock
                description: active ? I18n.tr("Caps Lock on") : I18n.tr("Caps Lock off")
            }
            StatusIcon {
                visible: KeyboardIndicators.available
                symbol: "pin"
                active: KeyboardIndicators.available && KeyboardIndicators.numLock
                description: active ? I18n.tr("Num Lock on") : I18n.tr("Num Lock off")
            }
            Row {
                visible: PowerService.present
                spacing: M3Tokens.spacing.extraSmall
                StatusIcon {
                    symbol: PowerService.charging ? "battery_android_bolt" : !isFinite(root.batteryPercent) ? "battery_android_question" : root.batteryPercent >= 95 ? "battery_android_full" : "battery_android_" + Math.max(0, Math.min(6, Math.floor(root.batteryPercent / 15)))
                    description: PowerService.full ? I18n.tr("Fully charged") : PowerService.charging ? I18n.tr("Charging") : PowerService.powerConnected ? I18n.tr("Plugged in") : I18n.tr("On battery")
                }
                StatusValue {
                    visible: root.showNumbers
                    text: isFinite(root.batteryPercent) ? Math.round(root.batteryPercent) + "%" : "—"
                }
            }
        }
    }

    component MediaButton: M3.IconButton {
        size: "s"
        tone: "onWallpaper"
        activeFocusOnTab: false
    }

    component StatusValue: M3.Label {
        height: root.rowHeight
        verticalAlignment: Text.AlignVCenter
        role: "bodyLarge"
        fontKind: "numeric"
        color: M3Tokens.color.m3onWallpaper
    }

    component StatusIcon: Item {
        id: status
        required property string symbol
        required property string description
        property bool active: true
        width: M3Tokens.dp(28)
        height: root.rowHeight
        Accessible.role: Accessible.StaticText
        Accessible.name: description
        MaterialSymbol {
            anchors.centerIn: parent
            text: status.symbol
            iconSize: M3Tokens.size.iconM
            color: Qt.alpha(M3Tokens.color.m3onWallpaper, status.active ? 1 : 0.5)
        }
    }
}
