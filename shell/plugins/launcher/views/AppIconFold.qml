pragma ComponentBehavior: Bound

import QtQuick
import qs.commons

// Only the artwork rides this hinge. The parent owns layout, text, input
// and the shared arrival clock. No extruded face survives the last frame.
Item {
    id: root

    required property real phase
    readonly property real amount: root.phase * (1.35 - 0.35 * root.phase)
    readonly property real artworkScale: 1 - root.amount * 0.2

    readonly property var faceTransform: backing.item ? [backing.item.hinge] : []
    Loader {
        id: backing
        anchors.fill: parent
        active: root.phase > 0 && root.width > 0 && root.height > 0 && M3Motion.detailActiveFor(root)
        enabled: false
        z: -1
        sourceComponent: Item {
            id: plate
            opacity: Math.min(1, root.amount * 2)
            readonly property Rotation hinge: Rotation {
                origin.x: plate.width / 2
                origin.y: plate.height / 2
                axis.x: 1
                axis.y: 0
                axis.z: 0
                angle: 67 * root.amount
            }

            // A nested right angle collapses to a line in Qt's software
            // renderer. Project both faces in the same space, sharing the
            // front's lower edge and the same pitch.
            Rectangle {
                id: edge
                width: parent.width * 0.94
                height: parent.height * 0.24
                anchors.horizontalCenter: parent.horizontalCenter
                y: plate.height * (1 + Math.cos(plate.hinge.angle * Math.PI / 180)) / 2
                bottomLeftRadius: height * 0.45
                bottomRightRadius: bottomLeftRadius
                antialiasing: true
                transform: Rotation {
                    origin.x: edge.width / 2
                    axis.x: 1
                    axis.y: 0
                    axis.z: 0
                    angle: plate.hinge.angle - 90
                }
                gradient: Gradient {
                    GradientStop { position: 0; color: M3Tokens.color.m3primary }
                    GradientStop {
                        position: 0.25
                        color: Qt.tint(M3Tokens.color.m3primary, Qt.alpha(M3Tokens.color.m3shadow, 0.28))
                    }
                    GradientStop {
                        position: 1
                        color: Qt.tint(M3Tokens.color.m3primary, Qt.alpha(M3Tokens.color.m3shadow, 0.68))
                    }
                }
            }
            Rectangle {
                anchors.fill: parent
                transform: plate.hinge
                topLeftRadius: width * 0.28
                topRightRadius: topLeftRadius
                bottomLeftRadius: width * 0.08
                bottomRightRadius: bottomLeftRadius
                antialiasing: true
                border.width: M3Tokens.dp(1)
                border.color: Qt.alpha(M3Tokens.color.m3primary, 0.6)
                gradient: Gradient {
                    GradientStop { position: 0; color: M3Tokens.color.m3surfaceContainerHighest }
                    GradientStop { position: 1; color: M3Tokens.color.m3surfaceContainerHigh }
                }
            }
        }
    }
}
