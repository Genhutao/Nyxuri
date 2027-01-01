import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.commons
import qs.ui
import qs.services
import qs.ui.m3 as M3

Scope {
    id: root

    // A lock or a suppression policy takes the surface down synchronously.
    // A numeric high-water mark keeps still-live old banners from reappearing
    // on unlock. History and native expiry stay with NotificationService.
    readonly property bool suppressed: GlobalStates.screenLocked || NotificationService.popupInhibited
    readonly property int hiddenId: root.suppressed ? NotificationService.idOffset : 0
    property int suppressedThrough: 0
    onHiddenIdChanged: root.suppressedThrough = Math.max(root.suppressedThrough, root.hiddenId)
    readonly property var popupRows: root.suppressed ? [] : NotificationService.popupList.filter(row =>
        row && row.popup !== false && row.notificationId > root.suppressedThrough)

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: popupWindow

            required property var modelData

            // Slot placement, not a private switch: the bar's existence is
            // the ledger's (StateProjection); the avoidance insets are the
            // topology projection's (ScreenBarLayout) — per-screen, per-edge,
            // autoHide bars reserve nothing. D4g 批四b: the selected-bar
            // bridge read retired (it could not see a rail on another entry).
            readonly property real topReserve: ScreenBarLayout.reservation(modelData, "top")
            readonly property real bottomReserve: ScreenBarLayout.reservation(modelData, "bottom")
            readonly property real leftReserve: ScreenBarLayout.reservation(modelData, "left")
            readonly property real rightReserve: ScreenBarLayout.reservation(modelData, "right")
            readonly property string notifPos: PersonalizationConfig.notificationPosition
            readonly property bool isBottom: notifPos.indexOf("bottom") === 0
            readonly property bool isLeft: notifPos.endsWith("left")
            readonly property bool isCenter: notifPos.endsWith("center")
            readonly property int edgeGap: M3Tokens.padding.large
            readonly property real availableWidth: Math.max(1, modelData.width - leftReserve - rightReserve - edgeGap * 2)
            readonly property real availableHeight: Math.max(1, modelData.height - topReserve - bottomReserve - edgeGap * 2)
            readonly property int notifWidth: Math.min(PersonalizationConfig.notificationWidth, availableWidth)
            readonly property real notifOpacity: PersonalizationConfig.notificationOpacity >= 0 ? PersonalizationConfig.notificationOpacity : Appearance.backgroundOpacity
            readonly property int padding: M3Tokens.dp(10)
            readonly property int shadowBuffer: Math.max(12, M3Tokens.dp(16))
            readonly property bool suppressed: root.suppressed
            readonly property bool hasPopups: !popupWindow.suppressed && root.popupRows.length > 0
            property bool keepMounted: false
            onSuppressedChanged: if (popupWindow.suppressed) popupWindow.keepMounted = false

            screen: modelData
            color: "transparent"
            exclusiveZone: 0
            WlrLayershell.namespace: "nyxuri-shell-notifications"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            visible: !popupWindow.suppressed && popupLoader.active && popupLoader.status === Loader.Ready
            mask: Region {
                item: popupWindow.hasPopups && popupLoader.item && popupLoader.item.visualOpacity > 0.05
                    ? popupLoader.item : null
            }

            anchors {
                top: !popupWindow.isBottom
                bottom: popupWindow.isBottom
                left: popupWindow.isLeft
                right: !popupWindow.isLeft && !popupWindow.isCenter
            }

            margins {
                top: !popupWindow.isBottom ? popupWindow.edgeOffset(popupWindow.topReserve) : 0
                bottom: popupWindow.isBottom ? popupWindow.edgeOffset(popupWindow.bottomReserve) : 0
                left: popupWindow.isLeft ? popupWindow.edgeOffset(popupWindow.leftReserve) : 0
                right: !popupWindow.isLeft && !popupWindow.isCenter ? popupWindow.edgeOffset(popupWindow.rightReserve) : 0
            }

            function edgeOffset(reserved) {
                return (reserved > 0 ? reserved + M3Tokens.spacing.medium : popupWindow.edgeGap) - popupWindow.shadowBuffer;
            }

            // Keep the layer surface fixed while dragging. On the inner
            // edge reserve enough transparent room to carry the whole
            // banner past its dismissal threshold. Only the card takes input.
            readonly property int dragSides: isCenter ? 2 : 1
            readonly property int dragRoom: Math.max(0, Math.floor(Math.min(notifWidth * 0.55, (availableWidth - notifWidth) / dragSides)))
            implicitWidth: notifWidth + shadowBuffer * 2 + dragRoom * dragSides
            implicitHeight: Math.ceil(popupLoader.height) + shadowBuffer * 2

            // No list, images, expiry animations or blur regions while idle.
            // The last closing card remains mounted only for its own exit.
            Loader {
                id: popupLoader
                anchors.verticalCenter: parent.verticalCenter
                x: popupWindow.shadowBuffer + (popupWindow.isLeft ? 0 : popupWindow.dragRoom) + (item?.slideOffset ?? 0)
                width: popupWindow.notifWidth
                active: !popupWindow.suppressed && (popupWindow.hasPopups || popupWindow.keepMounted)
                onLoaded: popupWindow.keepMounted = popupWindow.hasPopups

                sourceComponent: M3.RevealContainer {
                    id: notifReveal
                    readonly property real slideOffset: Math.max(-width * 0.55, Math.min(width * 0.55, content.bannerShift))
                    implicitHeight: Math.min(popupWindow.availableHeight, content.implicitHeight + 2 * popupWindow.padding)
                    open: popupWindow.hasPopups
                    originEdge: popupWindow.isBottom ? "bottom" : "top"
                    revealMode: "grow"
                    speed: M3Motion.fast
                    collapsedScale: 0.94
                    entryTilt: 0
                    slideDistance: M3Tokens.spacing.small
                    onClosed: if (!popupWindow.hasPopups) popupWindow.keepMounted = false

                    DepthTransition {
                        id: arrival
                        anchors.fill: parent
                        open: false
                        // A dismissed row loses its live actions immediately.
                        // Its retained pixels should keep following the swipe.
                        readonly property real swipeDepth: Math.min(0.55, Math.abs(notifReveal.slideOffset) / Math.max(1, content.width))
                        driven: notifReveal.fadeOnly ? 0 : M3Motion.revealDepth(notifReveal.visualOpacity, swipeDepth)
                        edge: notifReveal.originEdge
                        radius: cardBackground.radius

                        StyledRectangularShadow {
                            target: cardBackground
                        }

                        Rectangle {
                            id: cardBackground

                            anchors.fill: parent
                            radius: M3Tokens.resolvedRadius(M3Tokens.shape.largeIncreased, width, height)
                            color: Qt.alpha(M3Tokens.color.m3surfaceContainerLow, popupWindow.notifOpacity)
                            border.width: M3Tokens.size.divider
                            border.color: M3Tokens.surfaceBorder(Qt.alpha(M3Tokens.color.m3outlineVariant, 0.55))
                            clip: true
                            layer.enabled: M3Motion.defocusScale > 0 && PersonalizationConfig.shellBlurEnabled
                                && GraphicsInfo.api !== GraphicsInfo.Software
                                && notifReveal.visualOpacity > 0.01 && notifReveal.visualOpacity < 0.98
                            layer.effect: TransitionBlur { progress: notifReveal.visualOpacity }

                            PointerRelief {
                                anchors.fill: parent
                                anchors.margins: M3Tokens.dp(3)
                                z: 1
                                radius: Math.max(0, cardBackground.radius - anchors.margins)
                                reveal: notifReveal
                                tracking: notifReveal.settled && !content.inMotion
                                transition: arrival.progress
                            }

                            NotificationContent {
                                id: content
                                anchors.fill: parent
                                anchors.margins: popupWindow.padding
                                manager: NotificationService
                                notifications: root.popupRows
                                retainOnExit: true
                                swipeEnabled: true
                            }
                        }
                    }

                    CompositorBlurRegion {
                        targetWindow: popupWindow
                        backgroundItem: cardBackground
                        blurEnabled: popupWindow.hasPopups && notifReveal.settled && !arrival.lifted && !content.inMotion
                        radius: cardBackground.radius
                    }
                }
            }
        }
    }
}
