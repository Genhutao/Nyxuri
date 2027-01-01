pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3
import "../common"
import "../components"

// A single transparent content surface inside StyledPopup. The owning bar
// supplies typography, density, player filter and available output width.
Rectangle {
    id: root

    signal closeRequested
    property bool presented: false
    property var widgetBar: null
    property var widgetEntry: null
    property real availableWidth: M3Tokens.dp(480)
    property var player: MprisController.barActivePlayer
    readonly property bool isPlaying: !!root.player?.isPlaying
    readonly property bool canControl: !!root.player?.canControl
    readonly property bool software: root.GraphicsInfo.api === GraphicsInfo.Software
    readonly property real fontScale: BarScale.fontForPopup(root.widgetBar, root.widgetEntry)
    readonly property real iconScale: BarScale.iconForPopup(root.widgetBar, root.widgetEntry)
    readonly property string fontFamily: BarScale.fontFamilyFor(root.widgetBar, root.widgetEntry)
    readonly property real padding: M3Tokens.padding.small
    readonly property real thumbSize: Math.max(M3Tokens.dp(64), Math.min(M3Tokens.dp(96), Math.round(M3Tokens.dp(76) * root.iconScale)))
    readonly property real duration: Math.max(0, Number(root.player?.length) || 0)
    readonly property real elapsed: Math.max(0, Math.min(root.duration, Number(root.player?.position) || 0))
    readonly property string trackKey: [root.player?.uniqueId, root.player?.trackTitle, root.player?.trackArtist].join("\u001f")
    readonly property bool interactive: root.presented && !GlobalStates.screenLocked
    readonly property bool timeline: root.duration > 0 && isFinite(root.duration)
    readonly property bool artwork: root.width >= root.thumbSize + M3Tokens.dp(188)
    readonly property bool showTimes: root.width >= M3Tokens.dp(216)

    // A seek belongs to the current player and track. A handoff during the
    // drag cancels the operation instead of jumping the replacement stream.
    function cancelSeek(): void {
        if (seek && seek.pressed)
            seek.interrupted = true;
    }
    onPlayerChanged: root.cancelSeek()
    onTrackKeyChanged: root.cancelSeek()

    function formatTime(seconds): string {
        const total = Math.max(0, Math.floor(seconds || 0));
        const minutes = Math.floor(total / 60);
        const rest = total % 60;
        return minutes + ":" + (rest < 10 ? "0" : "") + rest;
    }

    implicitWidth: Math.max(0, Math.min(root.availableWidth, M3Tokens.dp(320) + Math.max(0, root.fontScale - 1) * M3Tokens.dp(92)))
    implicitHeight: body.implicitHeight + root.padding * 2
    color: "transparent"

    Keys.onEscapePressed: event => {
        root.closeRequested();
        event.accepted = true;
    }

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: root.padding
        spacing: M3Tokens.spacing.extraSmall
        RowLayout {
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.medium

            Rectangle {
                id: thumb
                visible: root.artwork
                Layout.preferredWidth: root.thumbSize
                Layout.preferredHeight: root.thumbSize
                radius: M3Tokens.resolvedRadius(M3Tokens.shape.medium, width, height)
                color: M3Tokens.color.m3secondaryContainer
                HoverHandler {
                    id: coverPointer
                    enabled: root.interactive && thumbImage.status === Image.Ready && BarMotion.travelFor(thumb)
                    blocking: false
                }
                Item {
                    id: thumbMaskBox
                    anchors.fill: parent
                    transform: coverPlane.transforms
                    layer.enabled: root.artwork && !root.software && thumbImage.status === Image.Ready
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: thumbMaskBox.width
                            height: thumbMaskBox.height
                            radius: M3Tokens.resolvedRadius(M3Tokens.shape.medium, width, height)
                            color: "white"
                            antialiasing: true
                        }
                    }
                    Image {
                        id: thumbImage
                        anchors.fill: parent
                        anchors.margins: root.software ? M3Tokens.spacing.extraSmall : 0
                        source: root.artwork ? (root.player?.trackArtUrl ?? "") : ""
                        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        visible: status === Image.Ready
                        opacity: visible ? 1 : 0
                        Behavior on opacity {
                            enabled: root.presented && BarMotion.detailFor(thumbMaskBox)
                            M3.EffectsAnim { speed: M3Motion.fast }
                        }
                    }
                    M3.ArtworkPlane {
                        id: coverPlane
                        anchors.fill: parent
                        radius: thumb.radius
                        permitted: coverPointer.enabled
                        engaged: coverPointer.hovered
                        contact: active ? Qt.point(coverPointer.point.position.x / Math.max(width, 1),
                                                   coverPointer.point.position.y / Math.max(height, 1)) : Qt.point(0.5, 0.5)
                    }
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "music_note"
                    iconSize: Math.round(root.thumbSize * 0.44)
                    color: M3Tokens.color.m3onSecondaryContainer
                    visible: thumbImage.status !== Image.Ready
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: M3Tokens.spacing.extraSmall
                MediaCaption {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    presented: root.presented
                    text: root.player?.trackTitle || I18n.tr("No media")
                    font.family: root.fontFamily
                    font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * root.fontScale
                    font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry, Font.DemiBold)
                    color: M3Tokens.color.m3onSurface
                }
                MediaCaption {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    presented: root.presented
                    text: root.player?.trackArtist || I18n.tr("Not playing")
                    font.family: root.fontFamily
                    font.pixelSize: M3Tokens.type.baseline.bodySmall.size * root.fontScale
                    font.weight: BarScale.fontWeightFor(root.widgetBar, root.widgetEntry)
                    color: M3Tokens.color.m3onSurfaceVariant
                }
                RowLayout {
                    Layout.alignment: Qt.AlignLeft
                    spacing: M3Tokens.spacing.small
                    enabled: root.interactive
                    BarIconAction {
                        implicitWidth: M3Tokens.dp(40)
                        implicitHeight: M3Tokens.dp(40)
                        accessibleName: I18n.tr("Previous track")
                        enabled: !!root.player?.canGoPrevious
                        icon: "skip_previous"
                        iconSize: M3Tokens.dp(22) * root.iconScale
                        ink: M3Tokens.color.m3onSurface
                        onClicked: MprisController.previousForPlayer(root.player)
                    }
                    BarIconAction {
                        implicitWidth: M3Tokens.dp(56)
                        implicitHeight: M3Tokens.dp(40)
                        accessibleName: root.isPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                        enabled: root.canControl
                        icon: root.isPlaying ? "pause" : "play_arrow"
                        iconSize: M3Tokens.dp(24) * root.iconScale
                        restingRadius: root.isPlaying ? M3Tokens.shape.medium : M3Tokens.shape.full
                        ink: M3Tokens.color.m3onPrimary
                        surfaceColor: M3Tokens.color.m3primary
                        onClicked: MprisController.playPauseForPlayer(root.player)
                    }
                    BarIconAction {
                        implicitWidth: M3Tokens.dp(40)
                        implicitHeight: M3Tokens.dp(40)
                        accessibleName: I18n.tr("Next track")
                        enabled: !!root.player?.canGoNext
                        icon: "skip_next"
                        iconSize: M3Tokens.dp(22) * root.iconScale
                        ink: M3Tokens.color.m3onSurface
                        onClicked: MprisController.nextForPlayer(root.player)
                    }
                }
            }
        }

        RowLayout {
            visible: root.timeline
            Layout.fillWidth: true
            spacing: M3Tokens.spacing.small
            TimeLabel {
                text: root.formatTime(seek.clampedValue)
            }
            M3.Slider {
                id: seek
                property bool interrupted: false
                Layout.fillWidth: true
                Layout.minimumWidth: M3Tokens.dp(48)
                accessibleName: I18n.tr("Playback position")
                enabled: root.interactive && root.timeline && !!root.player?.canSeek
                locked: interrupted
                from: 0
                to: root.timeline ? root.duration : 1
                value: root.elapsed
                stepSize: 1
                showStops: false
                showValueIndicator: false
                autoUpdateValue: false
                onPressedChanged: if (!pressed) interrupted = false
                onCommitted: position => {
                    if (enabled && !interrupted && root.player?.canSeek)
                        root.player.position = Math.min(root.duration, Math.max(0, position));
                }
            }
            TimeLabel {
                text: root.formatTime(root.duration)
            }
        }
    }

    component TimeLabel: StyledText {
        visible: root.showTimes
        font.pixelSize: Math.min(M3Tokens.type.baseline.bodyMedium.size, M3Tokens.type.baseline.labelSmall.size * root.fontScale)
        font.family: Fonts.numeric
        color: M3Tokens.color.m3onSurfaceVariant
        textFormat: Text.PlainText
    }
}
