pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.services
import "BarStyle.js" as BarStyle
import qs.ui.m3 as M3

LazyLoader {
    id: root

    property Item hoverTarget
    // Multi-bar popups and their click catchers must follow the target's
    // physical output even after a monitor has been added or reordered.
    readonly property var hostWindow: root.hoverTarget ? root.hoverTarget.QsWindow.window : null
    readonly property var hostScreen: root.hostWindow?.screen ?? root.widgetBar?.screen ?? Quickshell.screens[0] ?? null
    property bool hoverActivates: true
    property bool closeOnOutsideClick: false
    property bool popupHovered: false
    // D4d: the intent delay is the bar-level hoverPopoutDelay axis (150ms
    // default, D4d-1 decision — the old 400ms hardcode retired with it).
    property var widgetBar: null
    property var widgetEntry: null
    readonly property real textScale: BarScale.fontForPopup(root.widgetBar, root.widgetEntry)
    readonly property real glyphScale: BarScale.iconForPopup(root.widgetBar, root.widgetEntry)
    readonly property real maxBodyWidth: Math.max(1, (root.hostScreen?.width || 800)
        - 2 * (Appearance.sizes.elevationMargin + M3Tokens.spacing.medium)
        - (root.barVertical ? root.barThickness : 0))

    // Layouts recompute implicitWidth from their children on every polish.
    // A long SSID must not be able to widen a panel beyond the screen.
    property real preferredBodyWidth: 0
    readonly property real bodyWidth: root.preferredBodyWidth > 0
        ? Math.min(root.maxBodyWidth, Math.round(root.preferredBodyWidth * Math.max(1, root.textScale)))
        : (root.contentItem?.implicitWidth ?? 0)
    readonly property var barAxes: widgetBar ? widgetBar.axes : PersonalizationConfig.barAxes
    property int hoverOpenDelay: root.barAxes.hoverPopoutDelay
    // D4d: explicit-open path for click-driven popups (the lane overflow
    // button). The hover machinery stays untouched; pinnedOpen simply
    // forces active. Callers must move hosted items back OUT of the popup
    // content before clearing pinnedOpen — the window (and its content
    // tree) is destroyed on deactivate.
    property bool pinnedOpen: false
    default property Item contentItem
    property real popupBackgroundMargin: 0

    signal requestClose

    readonly property bool targetHovered: hoverTarget && (hoverTarget.containsMouse ?? hoverTarget.buttonHovered ?? false)

    // The popup stays up while the pointer is over the bar item OR over the popup
    // itself, with a grace period for the masked gap between them. Keying `active`
    // on the bar item alone made every popup close the moment you moved towards it.
    readonly property bool hoverWanted: !GlobalStates.screenLocked && root.hoverActivates && (root.targetHovered || root.popupHovered)
    property bool _hoverHold: false

    function togglePinned(): void {
        if (!root.hoverActivates && !GlobalStates.screenLocked)
            root.pinnedOpen = !root.pinnedOpen;
    }

    // Owners of relocated widgets have to move their loaders home before
    // the popup is released. Route all implicit closes through the owner.
    property Connections lockWatch: Connections {
        target: GlobalStates
        function onScreenLockedChanged(): void {
            if (!GlobalStates.screenLocked)
                return;
            root.hoverOpenTimer.stop();
            root.hoverCloseTimer.stop();
            root._hoverHold = false;
            root.popupHovered = false;
            if (root.pinnedOpen)
                root.requestClose();
        }
    }
    onHoverActivatesChanged: {
        if (!root.hoverActivates) {
            root.hoverOpenTimer.stop();
            root.hoverCloseTimer.stop();
            root._hoverHold = false;
        } else if (root.pinnedOpen) {
            root.requestClose();
        }
    }
    onHoverWantedChanged: {
        if (root.hoverWanted) {
            root.hoverCloseTimer.stop();
            if (!root._hoverHold)
                root.hoverOpenTimer.restart();
        } else {
            root.hoverOpenTimer.stop();
            if (!root.hoverActivates || GlobalStates.screenLocked)
                root._hoverHold = false;
            else if (root._hoverHold)
                root.hoverCloseTimer.restart();
        }
    }

    property Timer hoverOpenTimer: Timer {
        interval: root.hoverOpenDelay
        repeat: false
        onTriggered: {
            if (root.hoverWanted)
                root._hoverHold = true;
        }
    }

    // A property, not an inline child: the default property here is
    // `contentItem`, so a bare Timer never gets assigned and its id never exists.
    property Timer hoverCloseTimer: Timer {
        interval: 220
        repeat: false
        onTriggered: root._hoverHold = false
    }

    active: root.wantOpen || root._keepMounted
    readonly property bool wantOpen: root._hoverHold || root.pinnedOpen
    property bool _keepMounted: false

    onWantOpenChanged: {
        if (root.wantOpen)
            root._keepMounted = true;
    }

    onActiveChanged: {
        if (!root.active) {
            root.popupHovered = false;
            root._keepMounted = false;
        }
    }

    // B9.4: the bar edge is the single truth (end4 derived "right" from a
    // bottom bool, which sent a right-edge popup to the left side).
    // D4g 批四b: every StyledPopup instance is threaded its owning bar
    // (widgetBar), so the selected-bar bridge fallback retired with it.
    readonly property string barEdge: root.barAxes.position
    readonly property bool barVertical: root.barEdge === "left" || root.barEdge === "right"
    // B9.5/D4f: popups start after the outer edge margin the bar reserves.
    readonly property real barEdgeMargin: root.barAxes.edgeMargin
    readonly property real barThickness: (root.barVertical ? PersonalizationConfig.resolvedVerticalBarWidth(root.barAxes) : PersonalizationConfig.resolvedBarHeight(root.barAxes)) + root.barEdgeMargin

    property PanelWindow clickOutsideBackdrop: PanelWindow {
        screen: root.hostScreen
        visible: root.wantOpen && root.closeOnOutsideClick
        color: Qt.rgba(0, 0, 0, 1 / 255)
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:m3-popup-catcher"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: root.requestClose()
        }
    }

    component: PanelWindow {
        id: popupWindow
        screen: root.hostScreen

        property Item innerContent: root.contentItem

        // The pointer can leave before the lazy component has mounted.
        // An initially closed reveal has no closing animation to finish.
        Component.onCompleted: Qt.callLater(() => {
            if (!root.wantOpen && popupReveal.phase === "closed")
                root._keepMounted = false;
        })

        color: "transparent"
        anchors.left: root.barEdge !== "right"
        anchors.right: root.barEdge === "right"
        anchors.top: root.barEdge !== "bottom"
        anchors.bottom: root.barEdge === "bottom"

        implicitWidth: popupBackground.implicitWidth + Appearance.sizes.elevationMargin * 2 + root.popupBackgroundMargin
        implicitHeight: popupBackground.implicitHeight + Appearance.sizes.elevationMargin * 2 + root.popupBackgroundMargin

        readonly property real centerOffsetX: {
            // Layer-shell positions the whole window, including the shadow.
            const origin = root.hoverTarget?.mapToItem(null, (root.hoverTarget.width - popupWindow.implicitWidth) / 2, 0);
            const base = origin ? origin.x + (root.hostWindow?.margins?.left ?? 0) : 0;
            const maxLeft = (popupWindow.screen?.width ?? popupWindow.implicitWidth) - popupWindow.implicitWidth;
            return Math.max(0, Math.min(Math.round(base), maxLeft));
        }

        readonly property real centerOffsetY: {
            const origin = root.hoverTarget?.mapToItem(null, 0, (root.hoverTarget.height - popupWindow.implicitHeight) / 2);
            const base = origin ? origin.y + (root.hostWindow?.margins?.top ?? 0) : 0;
            const maxTop = (popupWindow.screen?.height ?? popupWindow.implicitHeight) - popupWindow.implicitHeight;
            return Math.max(0, Math.min(Math.round(base), maxTop));
        }

        mask: Region {
            item: root.wantOpen ? popupBackground : null
        }
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0

        margins {
            left: {
                if (root.barEdge === "right")
                    return 0;
                if (root.barEdge === "left")
                    return root.barThickness;
                return popupWindow.centerOffsetX;
            }
            top: {
                if (root.barEdge === "bottom")
                    return 0;
                if (root.barEdge === "top")
                    return root.barThickness;
                return popupWindow.centerOffsetY;
            }
            right: root.barEdge === "right" ? root.barThickness : 0
            bottom: root.barEdge === "bottom" ? root.barThickness : 0
        }

        WlrLayershell.namespace: "quickshell:m3-popup"
        WlrLayershell.layer: WlrLayer.Overlay

        HoverHandler {
            onHoveredChanged: root.popupHovered = hovered
        }

        M3.RevealContainer {
            id: popupReveal
            anchors {
                fill: parent
                leftMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.left)
                rightMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.right)
                topMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.top)
                bottomMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.bottom)
            }
            open: root.wantOpen
            originEdge: root.barEdge
            revealMode: "grow"
            speed: M3Motion.fast
            collapsedScale: 0.94
            onClosed: {
                if (!root.wantOpen)
                    root._keepMounted = false;
            }

            StyledRectangularShadow {
                target: popupBackground
            }

            Rectangle {
                id: popupBackground
                readonly property real margin: 8

                anchors.fill: parent

                implicitWidth: root.bodyWidth + margin * 2
                implicitHeight: (popupWindow.innerContent?.implicitHeight ?? 0) + margin * 2

                color: Appearance.colors.colLayer1Base
                radius: Appearance.rounding.large + 5
                border.width: 1
                border.color: Appearance.colors.colLayer0Border

                PointerRelief {
                    anchors.fill: parent
                    anchors.margins: M3Tokens.dp(3)
                    z: 1
                    radius: Math.max(0, popupBackground.radius - anchors.margins)
                    reveal: popupReveal
                }

                Component.onCompleted: {
                    if (popupWindow.innerContent) {
                        popupWindow.innerContent.parent = popupBackground;
                        popupWindow.innerContent.anchors.centerIn = popupBackground;
                    }
                }
            }
        }
    }
}
