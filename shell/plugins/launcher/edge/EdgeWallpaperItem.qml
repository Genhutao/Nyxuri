pragma ComponentBehavior: Bound

import QtQuick
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import qs.ui.m3 as M3

// Fork & Trim from references/caelestia/modules/launcher/items/WallpaperItem.qml
// Stripped of Caelestia.*, ClipRect, Elevation, Visual; wired to Nyxuri wallpaper data & L1/L2 tokens.
Item {
    id: root

    required property var modelData
    required property int index
    property bool activeCurrentWallpaper: false
    property bool quickKeys: false
    property real focusOffset: 0
    readonly property real inclination: root.PathView.onPath && root.focusOffset && preview.status === Image.Ready
        && M3Motion.detailActiveFor(root)
        ? M3Motion.planeAngle(root.previewWidth, root.focusOffset, 12) : 0

    signal clicked(int idx)

    // Preserve the center item's prominence when movement is disabled.
    scale: PathView.isCurrentItem ? 1 : 0.8
    opacity: PathView.onPath ? 1 : 0
    z: PathView.z ?? 0

    required property int previewWidth
    readonly property int previewHeight: Math.round(previewWidth * 9 / 16)

    implicitWidth: previewWidth + M3Tokens.padding.medium * 2
    implicitHeight: previewHeight + label.implicitHeight + M3Tokens.spacing.extraSmall + M3Tokens.padding.large + M3Tokens.padding.medium

    M3.StateLayer {
        id: feedback
        anchors.fill: parent
        radius: M3Tokens.shape.large
        hovered: itemMouse.containsMouse
        pressed: itemMouse.pressed
        color: M3Tokens.color.m3onSurface
    }

    MouseArea {
        id: itemMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Accessible.role: Accessible.ListItem
        Accessible.name: root.modelData?.title || ""
        Accessible.description: root.modelData?.path || ""
        Accessible.selected: root.PathView.isCurrentItem
        Accessible.onPressAction: root.clicked(root.index)
        onPressed: mouse => feedback.startRipple(mouse.x, mouse.y)
        onClicked: root.clicked(root.index)
    }

    Item {
        id: imageFrame
        anchors.horizontalCenter: parent.horizontalCenter
        y: M3Tokens.padding.large
        width: root.previewWidth
        height: root.previewHeight
        transform: Rotation {
            origin.x: imageFrame.width / 2
            origin.y: imageFrame.height / 2
            axis.x: 0
            axis.y: 1
            axis.z: 0
            angle: root.inclination
        }

        layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: imageFrame.width
                height: imageFrame.height
                radius: M3Tokens.innerRadius(M3Tokens.shape.large, M3Tokens.padding.medium)
                antialiasing: true
            }
        }

        Rectangle {
            anchors.fill: parent
            color: M3Tokens.color.m3surfaceContainer
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "image"
            iconSize: M3Tokens.size.iconXL
            color: M3Tokens.color.m3outline
        }

        Image {
            id: preview
            anchors.fill: parent
            source: root.modelData?.preview || ""
            sourceSize.width: root.previewWidth * 2
            sourceSize.height: root.previewHeight * 2
            asynchronous: true
            cache: true
            smooth: true
            fillMode: Image.PreserveAspectCrop
        }

        // Moving the path and switching views share one angle. Shade only
        // the receding side, leaving the center image and its caption clean.
        Loader {
            active: Math.abs(root.inclination) > 0
            anchors.fill: parent
            opacity: Math.min(1, Math.abs(root.inclination) / 6)
            sourceComponent: Rectangle {
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.alpha(M3Tokens.color.m3shadow, root.inclination < 0 ? 0.26 : 0.02) }
                    GradientStop { position: 1; color: Qt.alpha(M3Tokens.color.m3shadow, root.inclination > 0 ? 0.26 : 0.02) }
                }
            }
        }

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: M3Tokens.padding.small
            width: M3Tokens.size.controlXS
            height: width
            radius: height / 2
            color: M3Tokens.color.m3primaryContainer
            visible: root.activeCurrentWallpaper

            MaterialSymbol {
                anchors.centerIn: parent
                text: "check"
                iconSize: M3Tokens.size.iconS
                fill: 1
                color: M3Tokens.color.m3onPrimaryContainer
            }
        }
    }

    M3.Label {
        id: label
        anchors.top: imageFrame.bottom
        anchors.topMargin: M3Tokens.spacing.extraSmall
        anchors.horizontalCenter: parent.horizontalCenter
        width: imageFrame.width - M3Tokens.padding.medium * 2
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: (root.quickKeys && root.index < 9 ? "Alt+" + (root.index + 1) + " · " : "") + String(root.modelData?.title || "")
        textFormat: Text.PlainText
        role: "labelMedium"
        color: root.PathView.isCurrentItem ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurface
    }

    Behavior on scale {
        enabled: M3Motion.detailActiveFor(root) && M3Motion.travelScale > 0
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    Behavior on opacity {
        enabled: M3Motion.activeFor(root)
        M3.EffectsAnim {
            speed: M3Motion.normal
        }
    }
}
