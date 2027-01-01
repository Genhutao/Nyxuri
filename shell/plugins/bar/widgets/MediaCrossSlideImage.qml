import QtQuick
import QtQuick.Window
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import "../common"

Item {
    id: root

    property string source: ""
    property string transitionKey: ""
    property bool downloaded: true
    property real artRadius: 0
    property color placeholderColor: "transparent"
    property color iconColor: "white"
    property int iconSize: 16
    readonly property bool animated: BarMotion.detailFor(root)
    property real _arrival: 1
    readonly property real inclination: root.animated && root._arrival < 1
        ? M3Motion.planeAngle(root.width, 1 - root._arrival, 10) : 0

    // Drive the real image only once it is ready. No parallel cover loader
    // or retained image survives a track handoff.
    function settle(): void {
        arrival.stop();
        root._arrival = 1;
    }
    onAnimatedChanged: if (!root.animated && arrival) root.settle()
    onTransitionKeyChanged: if (arrival) root.settle()
    M3.EffectsAnim {
        id: arrival
        target: root
        property: "_arrival"
        speed: M3Motion.fast
        from: 0
        to: 1
    }

    clip: true

    Rectangle {
        id: placeholder
        anchors.fill: parent
        radius: root.artRadius
        color: root.placeholderColor
        visible: !artImage.visible

        MaterialSymbol {
            anchors.centerIn: parent
            text: "music_note"
            iconSize: Math.min(root.iconSize, root.width, root.height)
            color: root.iconColor
        }
    }

    Image {
        id: artImage
        anchors.fill: parent
        source: root.source
        asynchronous: true
        sourceSize: Qt.size(Math.max(1, Math.ceil(width * Screen.devicePixelRatio)), Math.max(1, Math.ceil(height * Screen.devicePixelRatio)))
        fillMode: Image.PreserveAspectCrop
        visible: root.downloaded && root.source.length > 0 && status === Image.Ready
        opacity: root._arrival
        scale: 1 + (1 - root._arrival) * 0.075 * M3Motion.travelScale
        // Reuse the cover's existing readiness envelope. No second image,
        // animation or track subscription is needed for the turn.
        transform: Rotation {
            origin.x: artImage.width / 2
            origin.y: artImage.height / 2
            axis.x: 0
            axis.y: 1
            axis.z: 0
            angle: root.inclination
        }
        onStatusChanged: {
            if (status === Image.Ready && root.animated)
                arrival.restart();
            else
                root.settle();
        }
    }
}
