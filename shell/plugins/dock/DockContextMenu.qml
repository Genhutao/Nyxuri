pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import "."
import qs.ui.m3 as M3

Loader {
    id: root

    property var model: []
    property Item anchorItem: null
    property bool anchorHovered: false
    readonly property string dockPosition: DockService.position
    readonly property bool isVertical: dockPosition === "left" || dockPosition === "right"
    readonly property bool popupAbove: !isVertical && dockPosition !== "top"
    readonly property int popupSide: isVertical ? (dockPosition === "left" ? Edges.Right : Edges.Left) : 0

    property real visualMargin: M3Tokens.spacing.medium
    property int closeOnHoverLostDelay: 650

    active: false
    visible: active

    function requestOpen() {
        root.active = true;
    }

    function updateAnchor() {
        if (item)
            item.anchor.updateAnchor();
    }

    function close() {
        if (item)
            item.close();
        else
            root.active = false;
    }

    sourceComponent: PopupWindow {
        id: popupWindow

        visible: true
        grabFocus: true
        color: "transparent"

        property bool closing: false
        property bool popupWasHovered: false
        readonly property real settledMargin: root.visualMargin

        implicitWidth: realContent.implicitWidth + 2 * settledMargin
        implicitHeight: realContent.implicitHeight + 2 * settledMargin

        mask: Region {
            item: realContent
        }

        anchor {
            adjustment: root.isVertical ? (PopupAdjustment.ResizeX | PopupAdjustment.SlideY) : (PopupAdjustment.ResizeY | PopupAdjustment.SlideX)
            item: root.anchorItem
            rect.x: 0
            rect.y: 0
            rect.width: root.anchorItem ? root.anchorItem.width : 1
            rect.height: root.anchorItem ? root.anchorItem.height : 1
            gravity: root.isVertical ? root.popupSide : (root.popupAbove ? Edges.Top : Edges.Bottom)
            edges: root.isVertical ? root.popupSide : (root.popupAbove ? Edges.Top : Edges.Bottom)
        }

        onClosed: {
            if (root.active)
                root.active = false;
        }

        Component.onCompleted: {
            Qt.callLater(() => {
                if (realContent && popupWindow && !popupWindow.closing)
                    realContent.forceActiveFocus();
            });
        }

        function close() {
            if (!M3Motion.enabled) {
                root.active = false;
                return;
            }
            popupWindow.closing = true;
        }

        // Transparent layer backdrop for reliable outside-click dismissal on Niri.
        PanelWindow {
            id: clickOutsideBackdrop
            screen: popupWindow.screen
            visible: popupWindow.visible && !popupWindow.closing
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nyxuri:dock-menu-backdrop"

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                onClicked: popupWindow.close()
            }
        }

        HoverHandler {
            id: popupHoverHandler
            onHoveredChanged: {
                if (hovered)
                    popupWindow.popupWasHovered = true;
            }
        }

        Timer {
            id: closeTimer
            interval: root.closeOnHoverLostDelay
            running: popupWindow.visible && !popupWindow.closing && !realContent.keyboardMode
                && !popupHoverHandler.hovered && !root.anchorHovered && popupWindow.popupWasHovered
            onTriggered: popupWindow.close()
        }

        CompositorBlurRegion {
            targetWindow: popupWindow
            backgroundItem: realContent
            blurEnabled: DockService.blurEnabled && menuReveal.presented
            radius: realContent.radius
        }

        M3.RevealContainer {
            id: menuReveal
            z: 1
            anchors {
                fill: parent
                margins: popupWindow.settledMargin
            }
            open: !popupWindow.closing
            originEdge: root.dockPosition
            revealMode: "grow"
            speed: M3Motion.fast
            slideDistance: M3Tokens.spacing.small
            collapsedScale: 0.96
            onClosed: {
                if (popupWindow.closing)
                    root.active = false;
            }

            DockMenuView {
                id: realContent
                anchors.fill: parent
                enabled: !popupWindow.closing
                model: root.model
                readonly property real shelf: DockService.dockHeight + DockService.edgeMargin
                maxWidth: Math.max(1, (popupWindow.screen?.width || 800) - 2 * popupWindow.settledMargin - (root.isVertical ? shelf : 0))
                maxHeight: Math.max(1, (popupWindow.screen?.height || 600) - 2 * popupWindow.settledMargin - (root.isVertical ? 0 : shelf))
                PointerRelief {
                    anchors.fill: parent
                    anchors.margins: M3Tokens.dp(3)
                    z: 1
                    radius: Math.max(0, realContent.radius - anchors.margins)
                    reveal: menuReveal
                }

                onDismissRequested: popupWindow.close()
            }
        }
    }
}
