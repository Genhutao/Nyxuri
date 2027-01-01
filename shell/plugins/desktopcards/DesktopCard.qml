pragma ComponentBehavior: Bound

import QtQuick
import qs.ui
import qs.commons
import qs.services
import qs.services.cards
import "./DesktopCardLayout.js" as DesktopCardLayout
import qs.commons.i18n

Item {
    id: root

    required property string tileId
    required property Item hostItem
    property bool active: true
    property bool feedbackAllowed: true
    property bool dragging: false
    property var placementController: null
    property real dragX: 0
    property real dragY: 0
    property real rawDragX: 0
    property real rawDragY: 0
    property real dragOffsetX: 0
    property real dragOffsetY: 0
    readonly property bool acceptsInput: root.active && root.enabled && root.visible && !GlobalStates.screenLocked
        && (!root.Window.window || root.Window.window.visible)
    readonly property bool canDrag: root.acceptsInput && root.hostItem !== null
        && SystemCardService.isFreeLayoutMode(SystemCardService.globalDesktopLayoutMode)
    onAcceptsInputChanged: {
        if (!root.acceptsInput && menu.visible)
            menu.close();
    }

    function updateDragPosition(x, y) {
        root.rawDragX = Number(x);
        root.rawDragY = Number(y);
        const point = PersonalizationConfig.desktopCardGridSnapEnabled ? DesktopCardLayout.snapPoint(root.rawDragX, root.rawDragY, root.width, root.height, root.hostItem.width, root.hostItem.height) : {
            "x": root.rawDragX,
            "y": root.rawDragY
        };
        // A raw move within the same snapped cell needs no new collision
        // solve. The first sample and the controller's final solve always run.
        if (root.dragging && point.x === root.dragX && point.y === root.dragY)
            return;
        root.dragX = point.x;
        root.dragY = point.y;
        if (root.placementController && typeof root.placementController.updateCardDrag === "function")
            root.placementController.updateCardDrag(root.dragX, root.dragY);
    }

    Accessible.role: Accessible.Pane
    Accessible.name: SystemCardService.cardName(root.tileId)

    // The slot, input mask, menu and drag coordinates stay in screen space.
    // Cards with embedded pickers receive light instead of a transform,
    // so even the edges of the buttons stay under the pointer.
    Item {
        id: face

        anchors.fill: parent
        scale: feedback.item && !cardContent.shellManagedSurface ? feedback.item.liftScale : 1
        transform: feedback.item && !cardContent.shellManagedSurface ? [feedback.item.tilt] : []

        Rectangle {
            anchors.fill: parent
            radius: Appearance.rounding.extraLarge
            visible: cardContent.shellManagedSurface
            color: BlurService.solidBackgroundColor(Appearance.m3colors.m3surfaceContainerHigh)
        }

        SystemCardContent {
            id: cardContent

            anchors.fill: parent
            tileId: root.tileId
            active: true
            useShellManagedSurface: true
        }
    }

    Loader {
        id: feedback

        readonly property bool pressed: root.canDrag && dragHandler.held
        readonly property bool engaged: pointer.hovered || pressed || root.dragging
        readonly property bool allowed: root.acceptsInput && root.feedbackAllowed && !menu.visible
            && root.width > 0 && root.height > 0 && M3Motion.detailActiveFor(root)
            && M3Motion.pointerAmount > 0

        anchors.fill: parent
        enabled: false
        active: false
        onAllowedChanged: active = allowed && engaged
        onEngagedChanged: {
            if (engaged && allowed)
                active = true;
        }

        sourceComponent: DesktopCardRelief {
            managedSurface: cardContent.shellManagedSurface
            engaged: feedback.engaged
            pressed: feedback.pressed
            dragging: root.dragging
            contact: root.dragging ? Qt.point(root.dragOffsetX, root.dragOffsetY)
                : feedback.pressed ? dragHandler.centroid.pressPosition : pointer.point.position
            onSettled: {
                if (!feedback.engaged)
                    feedback.active = false;
            }
        }
    }

    HoverHandler {
        id: pointer

        cursorShape: !root.canDrag ? Qt.ArrowCursor : dragHandler.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    }

    DragHandler {
        id: dragHandler

        property bool held: false

        function hostPoint() {
            return root.mapToItem(root.hostItem, centroid.position.x, centroid.position.y);
        }

        function follow(point) {
            const x = Math.max(0, Math.min(root.hostItem.width - root.width, point.x - root.dragOffsetX));
            const y = Math.max(0, Math.min(root.hostItem.height - root.height, point.y - root.dragOffsetY));
            root.updateDragPosition(x, y);
        }

        function cancelDrag() {
            held = false;
            if (!root.dragging)
                return;

            const point = root.mapToItem(root.hostItem, 0, 0);
            root.dragging = false;
            if (root.placementController && typeof root.placementController.cancelCardDrag === "function")
                root.placementController.cancelCardDrag(point.x, point.y);
        }

        function finishDrag() {
            if (!root.dragging)
                return;
            if (!root.canDrag) {
                dragHandler.cancelDrag();
                return;
            }

            const controller = root.placementController;
            if (controller && typeof controller.finishCardDrag === "function") {
                const positions = controller.finishCardDrag(root.dragX, root.dragY);
                if (Array.isArray(positions) && positions.length > 0)
                    SystemCardService.setDesktopScreenPositions(positions, false);
            }
            root.dragging = false;
            if (controller && typeof controller.completeCardDrag === "function")
                controller.completeCardDrag();
        }

        target: null
        enabled: root.canDrag
        acceptedButtons: Qt.LeftButton
        grabPermissions: PointerHandler.CanTakeOverFromAnything | PointerHandler.ApprovesTakeOverByAnything
        // A child picker may win the click. Its release can leave the
        // inactive centroid stale, whereas the passive grab always ends.
        onGrabChanged: transition => {
            held = transition === PointerDevice.GrabPassive || transition === PointerDevice.GrabExclusive;
            // Qt changes active to false before telling us whether the grab
            // ended normally or was canceled. Only a release may persist.
            if (transition === PointerDevice.UngrabExclusive)
                dragHandler.finishDrag();
            else if (transition === PointerDevice.CancelGrabExclusive)
                dragHandler.cancelDrag();
        }
        onEnabledChanged: {
            if (!enabled)
                dragHandler.cancelDrag();
        }
        onCanceled: dragHandler.cancelDrag()
        onActiveChanged: {
            if (active && root.canDrag) {
                const point = dragHandler.hostPoint();
                const down = root.mapToItem(root.hostItem, centroid.pressPosition.x, centroid.pressPosition.y);
                const visibleTopLeft = root.mapToItem(root.hostItem, 0, 0);
                if (root.placementController && typeof root.placementController.beginCardDrag === "function") {
                    const presented = root.placementController.beginCardDrag();
                    if (presented) {
                        visibleTopLeft.x = Number(presented.x);
                        visibleTopLeft.y = Number(presented.y);
                    }
                }
                // The first move can already be outside the card. Preserve
                // the original grab point across Qt's drag threshold.
                root.dragOffsetX = down.x - visibleTopLeft.x;
                root.dragOffsetY = down.y - visibleTopLeft.y;
                dragHandler.follow(point);
                root.dragging = true;
            }
        }
        onCentroidChanged: {
            if (active && root.dragging)
                dragHandler.follow(dragHandler.hostPoint());
        }
    }

    MouseArea {
        id: contextPointer

        anchors.fill: parent
        enabled: root.acceptsInput
        acceptedButtons: Qt.RightButton
        hoverEnabled: true
        onPressed: menu.open()
    }

    StyledMenu {
        id: menu

        StyledMenuItem {
            iconName: "dock_to_right"
            text: I18n.tr("Return to sidebar")
            onTriggered: SystemCardService.setContainer(root.tileId, "sidebar", "")
        }
    }
}
