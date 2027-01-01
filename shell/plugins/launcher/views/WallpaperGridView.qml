pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.services
import qs.ui
import ".."
import qs.ui.m3 as M3

GridView {
    id: root

    required property SpotlightStyle style
    required property var results
    required property var wallpaperModel
    required property int selectedIndex
    property bool hasMore: false
    property bool activeMode: false
    property bool quickKeys: false
    property ResultArrival arrival
    property real viewportMaskRadius: M3Tokens.shape.large
    property real bottomSpacer: 0
    readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)

    readonly property int columnCount: style.wallpaperColumnsForWidth(width)
    readonly property real computedCellWidth: width / Math.max(1, columnCount)
    readonly property real previewWidth: Math.max(1, computedCellWidth - style.wallpaperGridGap)
    readonly property real previewHeight: previewWidth / style.wallpaperPreviewAspectRatio
    readonly property real computedCellHeight: previewHeight + style.wallpaperLabelGap + style.wallpaperLabelHeight + style.wallpaperGridGap

    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal moreRequested(int minimumCount)

    function checkLoadMore(): void {
        if (!root.activeMode || !root.hasMore)
            return;
        const remaining = contentHeight - contentY - height;
        if (remaining > computedCellHeight * 1.5)
            return;
        root.moreRequested(count + columnCount * 4);
    }

    clip: true
    layer.enabled: visible && GraphicsInfo.api !== GraphicsInfo.Software
    layer.effect: OpacityMask {
        maskSource: Rectangle {
            width: root.width
            height: root.height
            color: "white"
            antialiasing: true
            topLeftRadius: root.maskRadius
            topRightRadius: root.maskRadius
            bottomLeftRadius: root.maskRadius
            bottomRightRadius: root.maskRadius
        }
    }
    footer: Item {
        width: root.width
        height: root.bottomSpacer
    }
    model: activeMode ? wallpaperModel : null
    currentIndex: selectedIndex
    cellWidth: computedCellWidth
    cellHeight: computedCellHeight
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
    highlight: Item {}
    highlightMoveDuration: style.resultScrollDuration
    cacheBuffer: 0
    property bool pointerReady: false
    onContentYChanged: {
        root.pointerReady = false;
        checkLoadMore();
    }
    onMovementStarted: if (root.visible && root.arrival?.running) root.arrival.settle()
    onSelectedIndexChanged: if (root.visible && selectedIndex > 0 && root.arrival?.running) root.arrival.settle()
    onHeightChanged: Qt.callLater(checkLoadMore)
    onCountChanged: Qt.callLater(checkLoadMore)

    ScrollBar.vertical: StyledScrollBar {}
    WheelScrollController {
        flickable: root
    }

    delegate: Item {
        id: wallpaperDelegate

        required property int index
        required property string wallpaperPath
        readonly property var entry: root.results[wallpaperDelegate.index] || ({})
        readonly property bool selected: wallpaperDelegate.index === root.selectedIndex
        readonly property bool isCurrentWallpaper: {
            const wp = ActionGateway.wallpaperHost;
            if (!wp)
                return false;
            const cur = wp.currentWallpaper || (wp.wallpaperForScreen ? wp.wallpaperForScreen("") : "");
            if (wp.normalizedPath)
                return wp.normalizedPath(wallpaperDelegate.entry.path) === wp.normalizedPath(cur);
            return String(wallpaperDelegate.entry.path || "").trim() === String(cur || "").trim();
        }

        width: root.cellWidth
        height: root.cellHeight

        M3.Surface {
            id: wallpaperCard

            anchors.fill: parent
            anchors.margins: root.style.wallpaperGridGap / 2
            transform: Translate {
                y: root.arrival?.offset(Math.floor(wallpaperDelegate.index / root.columnCount)) ?? 0
            }
            radius: root.maskRadius
            surfaceColor: wallpaperDelegate.selected ? M3Tokens.color.m3secondaryContainer : "transparent"

            M3.StateLayer {
                id: feedback
                anchors.fill: parent
                hovered: wallpaperMouse.containsMouse
                pressed: wallpaperMouse.pressed
                color: wallpaperDelegate.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
            }

            Item {
                id: previewFrame

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: width / root.style.wallpaperPreviewAspectRatio
                transform: previewPlane.transforms

                layer.enabled: GraphicsInfo.api !== GraphicsInfo.Software
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: previewFrame.width
                        height: previewFrame.height
                        radius: wallpaperCard.radius
                        antialiasing: true
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: M3Tokens.color.m3surfaceContainerHigh
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "image"
                    iconSize: M3Tokens.size.iconL
                    fill: 1
                    color: M3Tokens.color.m3outline
                }

                Image {
                    id: wallpaperPreview
                    anchors.fill: parent
                    source: wallpaperDelegate.entry.preview || ""
                    sourceSize.width: Math.ceil(previewFrame.width * 2)
                    sourceSize.height: Math.ceil(previewFrame.height * 2)
                    asynchronous: true
                    cache: true
                    smooth: true
                    fillMode: Image.PreserveAspectCrop
                    property real zoom: previewFrame.layer.enabled && (wallpaperMouse.containsMouse || wallpaperDelegate.selected)
                        ? root.style.wallpaperHoverScale : 1
                    scale: 1 + (zoom - 1) * (1 - previewPlane.intensity)

                    Behavior on zoom {
                        enabled: M3Motion.detailEnabled && M3Motion.activeFor(wallpaperDelegate)
                        M3.SpatialAnim {
                            speed: M3Motion.fast
                        }
                    }
                }

                M3.ArtworkPlane {
                    id: previewPlane
                    anchors.fill: parent
                    radius: previewFrame.layer.enabled ? wallpaperCard.radius : 0
                    permitted: wallpaperPreview.status === Image.Ready && root.activeMode && !root.moving
                        && root.pointerReady && !root.arrival?.running
                    engaged: wallpaperMouse.containsMouse
                    contact: active ? Qt.point(wallpaperMouse.mouseX / Math.max(1, width),
                                               wallpaperMouse.mouseY / Math.max(1, height)) : Qt.point(0.5, 0.5)
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: M3Tokens.padding.small
                    width: root.style.wallpaperCurrentMarkSize
                    height: width
                    radius: width / 2
                    color: M3Tokens.color.m3primaryContainer
                    visible: wallpaperDelegate.isCurrentWallpaper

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
                id: title
                anchors.top: previewFrame.bottom
                anchors.topMargin: root.style.wallpaperLabelGap
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: M3Tokens.padding.small
                anchors.rightMargin: M3Tokens.padding.small
                height: root.style.wallpaperLabelHeight
                text: (root.quickKeys && wallpaperDelegate.index < 9 ? "Alt+" + (wallpaperDelegate.index + 1) + " · " : "") + (wallpaperDelegate.entry.title || "")
                color: wallpaperDelegate.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                role: "labelLarge"
                font.weight: Font.Medium
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
            }
        }

        MouseArea {
            id: wallpaperMouse
            anchors.fill: wallpaperCard
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            Accessible.role: Accessible.ListItem
            Accessible.name: wallpaperDelegate.entry.title || ""
            Accessible.description: wallpaperDelegate.entry.path || ""
            Accessible.selected: wallpaperDelegate.selected
            Accessible.onPressAction: root.activationRequested(wallpaperDelegate.index)
            onPressed: mouse => feedback.startRipple(mouse.x, mouse.y)
            onPositionChanged: {
                if (containsMouse) {
                    root.pointerReady = true;
                    root.selectionRequested(wallpaperDelegate.index);
                }
            }
            onClicked: {
                root.selectionRequested(wallpaperDelegate.index);
                root.activationRequested(wallpaperDelegate.index);
            }
        }

        PopupToolTip {
            extraVisibleCondition: wallpaperMouse.containsMouse && title.truncated
            text: wallpaperDelegate.entry.path || ""
        }
    }
}
