pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import qs.commons
import qs.ui
import qs.services
import ".."
import qs.ui.m3 as M3

GridView {
    id: root

    required property SpotlightStyle style
    required property var results
    required property int selectedIndex
    property bool quickKeys: false
    property ResultArrival arrival
    property bool hasMore: false
    property real viewportMaskRadius: M3Tokens.shape.large
    property real bottomSpacer: 0
    readonly property real maskRadius: Math.min(root.viewportMaskRadius, width / 2, height / 2)
    readonly property int columns: Math.max(1, Math.min(PersonalizationConfig.spotlightGridColumns, Math.floor(width / style.appGridCellWidth)))

    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal moreRequested

    function checkLoadMore() {
        if (!visible || !hasMore || contentY <= 0 || contentHeight - contentY - height > cellHeight * 2)
            return;
        const y = contentY;
        const before = count;
        root.moreRequested();
        if (root.results.length > before) {
            root.forceLayout();
            root.contentY = y;
        }
    }
    // WheelScrollController can move content without a native Flickable
    // gesture. Never create transient artwork on rows passing the cursor.
    property bool pointerReady: false
    property bool _pointerSelecting: false
    onContentYChanged: {
        root.pointerReady = false;
        if (root.visible && !atYBeginning && root.arrival?.running)
            root.arrival.settle();
        if (hasMore)
            Qt.callLater(root.checkLoadMore);
    }
    onMovementStarted: if (root.visible && root.arrival?.running) root.arrival.settle()
    onSelectedIndexChanged: if (root.visible && !root._pointerSelecting && selectedIndex > 0 && root.arrival?.running) root.arrival.settle()

    model: root.results
    currentIndex: count ? root.selectedIndex : -1
    cellWidth: Math.max(1, width / columns)
    cellHeight: root.style.appGridCellHeight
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
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationEnabled: false
    interactive: !LauncherState.externalDragActive
    highlight: Item {}
    highlightMoveDuration: root.style.resultScrollDuration

    ScrollBar.vertical: StyledScrollBar {}
    WheelScrollController {
        flickable: root
    }

    delegate: Item {
        id: tile

        required property int index
        required property var modelData
        readonly property int row: Math.floor(tile.index / root.columns)
        readonly property bool selected: tile.index === root.selectedIndex
        width: root.cellWidth
        height: root.cellHeight

        M3.Surface {
            id: tileSurface

            anchors.fill: parent
            anchors.margins: root.style.appGridGap / 2
            transform: Translate {
                y: root.arrival?.slide(tile.row) ?? 0
            }
            radius: tileMouse.pressed ? M3Tokens.shape.small : root.maskRadius
            surfaceColor: tile.selected ? M3Tokens.color.m3secondaryContainer : "transparent"
            scale: tileMouse.pressed ? root.style.appGridPressedScale : 1
            animateRadius: M3Motion.detailEnabled

            Behavior on scale {
                enabled: M3Motion.detailEnabled && M3Motion.activeFor(tile)
                M3.SpatialAnim {
                    speed: M3Motion.fast
                }
            }

            M3.StateLayer {
                id: feedback
                anchors.fill: parent
                hovered: tileMouse.containsMouse
                pressed: tileMouse.pressed
                color: tile.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
            }

            AppIconFold {
                id: fold
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: M3Tokens.padding.medium
                width: Math.max(0, Math.min(root.style.appGridIconSize, parent.width - M3Tokens.padding.large))
                height: width
                phase: tile.index < Math.min(root.columns * 2, 8) && tile.y < root.height
                    ? root.arrival?.fold(tile.row) ?? 0 : 0

                ApplicationIcon {
                    id: appIcon
                    anchors.fill: parent
                    active: !tile.modelData.symbol
                    visible: active
                    applicationId: tile.modelData.appObject?.id || ""
                    desktopEntry: tile.modelData.appObject ?? null
                    iconPath: tile.modelData.icon || ""
                    sourceScale: 2
                    ink: tile.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurfaceVariant
                    property real hoverScale: tile.selected || tileMouse.containsMouse ? root.style.appGridHoverScale : 1
                    scale: fold.artworkScale * (1 + (hoverScale - 1) * (1 - appPlane.intensity * 0.5))
                    transform: fold.phase > 0 ? fold.faceTransform : appPlane.transforms

                    Behavior on hoverScale {
                        enabled: M3Motion.detailEnabled && M3Motion.activeFor(tile)
                        M3.SpatialAnim {
                            speed: M3Motion.fast
                        }
                    }
                    M3.ArtworkPlane {
                        id: appPlane
                        anchors.fill: parent
                        reflective: false
                        permitted: appIcon.hasArtwork && !LauncherState.externalDragActive && !root.moving
                            && root.pointerReady && !root.arrival?.running
                        engaged: tileMouse.containsMouse
                        contact: active ? Qt.point(tileMouse.mouseX / Math.max(1, tileMouse.width),
                                                   tileMouse.mouseY / Math.max(1, tileMouse.height)) : Qt.point(0.5, 0.5)
                    }
                }

                Item {
                    id: appSymbol
                    anchors.centerIn: appIcon
                    width: appIcon.width
                    height: width
                    visible: !!tile.modelData.symbol
                    scale: appIcon.scale
                    transform: fold.faceTransform

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: tile.modelData.symbol || ""
                        iconSize: appIcon.width
                        color: tile.selected ? M3Tokens.color.m3onSecondaryContainer : (tile.modelData.appObject?.dragOnly ? M3Tokens.color.m3onSurfaceVariant : M3Tokens.color.m3primary)
                        transform: Scale {
                            origin.x: appSymbol.width / 2
                            xScale: tile.modelData.appObject?.id === ApplicationService.smallSpaceApplication.id ? 0.5 : 1
                        }
                    }
                }
            }

            M3.Label {
                id: appName

                anchors.top: fold.bottom
                anchors.topMargin: M3Tokens.spacing.small
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: M3Tokens.padding.small
                height: root.style.appGridLabelHeight
                text: tile.modelData.title
                textFormat: Text.PlainText
                role: "bodyMedium"
                emphasized: tile.selected
                color: tile.selected ? M3Tokens.color.m3onSecondaryContainer : M3Tokens.color.m3onSurface
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                maximumLineCount: 2
                wrapMode: Text.Wrap
                elide: Text.ElideRight
            }

            M3.Label {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: M3Tokens.padding.small
                visible: root.quickKeys && tile.index < 9
                text: String(tile.index + 1)
                role: "labelLarge"
                emphasized: true
                color: M3Tokens.color.m3primary
            }
        }

        MouseArea {
            id: tileMouse

            anchors.fill: tileSurface
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            Accessible.description: tile.modelData.subtitle || ""
            Accessible.name: tile.modelData.title
            Accessible.role: Accessible.ListItem
            Accessible.selected: tile.selected
            Accessible.onPressAction: root.activationRequested(tile.index)
            onPositionChanged: {
                if (containsMouse) {
                    root.pointerReady = true;
                    // Hover moves the highlight, without snapping every
                    // entering icon flat. Press, scroll and keyboard settle.
                    root._pointerSelecting = true;
                    root.selectionRequested(tile.index);
                    root._pointerSelecting = false;
                }
            }
            onPressed: mouse => {
                if (root.arrival?.running)
                    root.arrival.settle();
                feedback.startRipple(mouse.x, mouse.y);
                appDrag.resetGesture();
            }
            onClicked: {
                if (appDrag.dragged)
                    return;
                root.selectionRequested(tile.index);
                root.activationRequested(tile.index);
            }
        }

        SpotlightAppDrag {
            id: appDrag
            hitTarget: tileMouse
            desktopId: tile.modelData.appObject ? String(tile.modelData.appObject.id) : ""
            iconItem: tile.modelData.symbol ? appSymbol : appIcon
        }

        PopupToolTip {
            extraVisibleCondition: tileMouse.containsMouse && (appName.truncated || !!tile.modelData.appObject?.dragOnly) && !LauncherState.externalDragActive
            text: tile.modelData.appObject?.dragOnly ? tile.modelData.subtitle : tile.modelData.title
        }
    }
}
