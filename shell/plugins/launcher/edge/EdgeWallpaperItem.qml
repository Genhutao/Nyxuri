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

    signal clicked(int idx)

    scale: 0.5
    opacity: 0
    z: PathView.z ?? 0

    Component.onCompleted: {
        scale = Qt.binding(() => PathView.isCurrentItem ? 1 : PathView.onPath ? 0.8 : 0);
        opacity = Qt.binding(() => PathView.onPath ? 1 : 0);
    }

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
            anchors.fill: parent
            source: root.modelData?.preview || ""
            sourceSize.width: root.previewWidth * 2
            sourceSize.height: root.previewHeight * 2
            asynchronous: true
            cache: true
            smooth: true
            fillMode: Image.PreserveAspectCrop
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
        M3.SpatialAnim {
            speed: M3Motion.normal
        }
    }

    Behavior on opacity {
        M3.EffectsAnim {
            speed: M3Motion.normal
        }
    }
}
