pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.commons
import qs.ui
import "."
import qs.ui.m3 as M3

Item {
    id: root

    property bool vertical: false
    property bool interactive: true
    property string dockPosition: DockService.position
    property real availableSpan: -1
    readonly property bool floatStyle: DockService.style === "float"
    readonly property bool pillStyle: DockService.style === "pill"
    // DockSurface enables only the active axis. Keep its model during auto-hide
    // so the reveal area still follows the shelf size.
    readonly property bool modelActive: root.enabled && DockService.enabled
    readonly property bool acceptsInput: root.interactive && root.visible && root.modelActive
    readonly property var toplevelsByKey: root.modelActive ? DockService.toplevelsByKey : ({})

    readonly property real itemGap: root.floatStyle ? M3Tokens.spacing.extraSmall : M3Tokens.dp(root.pillStyle ? 6 : 2)
    // The service inserts at most one divider. A short shelf never creates
    // a pager. Do not load a large application model while a layer is sizing.
    readonly property real naturalSpan: {
        if (!root.modelActive)
            return 0;
        const items = DockService.dockItems;
        const extent = items.length * (DockService.slotSize + root.itemGap) - root.itemGap;
        return Math.max(0, extent - (items.some(item => item.isSeparator) ? DockService.slotSize - M3Tokens.spacing.small : 0));
    }
    readonly property bool overflow: root.availableSpan >= 0 && root.naturalSpan > root.availableSpan
    readonly property var pageItems: root.overflow ? (pager.item?.pageItems ?? []) : null
    readonly property real appSpan: root.overflow ? pager.item?.pageSpan ?? 0 : root.naturalSpan
    readonly property real totalSpan: root.overflow ? pager.item?.shelfSpan ?? 0 : root.naturalSpan
    readonly property real inset: root.vertical ? listView.y : listView.x
    readonly property real pageTurn: pager.item?.turn ?? 0
    readonly property bool visiting: !!pager.item?.visiting
    readonly property bool keyboardActive: listView.activeFocus

    // Preserve the keyboard slot on page turns, including a shorter last page.
    // A divider has no activation role and must never take focus.
    function focusSlot(index, direction) {
        if (!root.acceptsInput)
            return;
        listView.forceLayout();
        const count = listView.count;
        let target = Math.min(count - 1, Math.max(0, index));
        if (listView.itemAtIndex(target)?.isSeparator)
            target += direction;
        const button = listView.itemAtIndex(target);
        if (button?.enabled)
            button.forceActiveFocus(Qt.TabFocusReason);
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && root.dragActive) {
            root.cancelInteraction();
            event.accepted = true;
            return;
        }
        if (!pager.item || !root.acceptsInput || root.dragActive || root.pressTarget || root.contextMenuOpen)
            return;
        const next = event.key === (root.vertical ? Qt.Key_Down : Qt.Key_Right);
        const previous = event.key === (root.vertical ? Qt.Key_Up : Qt.Key_Left);
        const advance = event.key === Qt.Key_PageDown;
        if (!next && !previous && !advance && event.key !== Qt.Key_PageUp)
            return;
        const direction = next || advance ? 1 : -1;
        let index = -1;
        for (let i = 0; i < listView.count; ++i) {
            if (listView.itemAtIndex(i)?.activeFocus) {
                index = i;
                break;
            }
        }
        event.accepted = true;
        if (next || previous) {
            if (index < 0 && previous)
                index = listView.count;
            index += direction;
            if (index >= 0 && index < listView.count) {
                root.focusSlot(index, direction);
                return;
            }
            index = next ? 0 : DockService.dockItems.length;
        }
        if (pager.item.step(direction))
            Qt.callLater(root.focusSlot, index, direction);
    }

    Loader {
        id: pager
        anchors.fill: parent
        active: root.overflow && root.availableSpan > 0
        sourceComponent: DockPager {
            owner: root
            entries: DockService.dockItems
            vertical: root.vertical
            availableSpan: root.availableSpan
            gap: root.itemGap
            enabled: root.acceptsInput
            onChanging: root.closeContextMenu(true)
        }
    }

    readonly property bool spatial: M3Motion.detailActiveFor(root) && M3Motion.travelScale > 0
    readonly property bool lensActive: root.acceptsInput && root.floatStyle && root.spatial
    // The pointer is sampled across the full list, including gaps. Animate
    // engagement only. Retargeting a spring on every move lags behind a mouse.
    property real pointerAxis: 0
    property real engagement: 0
    // A drag inherits the last sample. Let the whole lens recede from that
    // pose while the picked icon moves. A hidden or disabled shelf snaps flat.
    readonly property bool tracking: root.lensActive && !root.dragActive && lens.hovered
    onLensActiveChanged: if (!root.lensActive && engage) {
        engage.stop();
        root.engagement = 0;
    }
    onTrackingChanged: {
        if (!root.lensActive)
            return;
        lens.sample();
        engage.stop();
        engage.to = root.tracking ? 1 : 0;
        engage.start();
    }
    M3.SpatialAnim {
        id: engage
        target: root
        property: "engagement"
        speed: M3Motion.fast
        schemeOverride: "standard"
    }

    HoverHandler {
        id: lens
        parent: listView
        enabled: root.lensActive && !root.dragActive
        blocking: false
        function sample() {
            if (root.tracking)
                root.pointerAxis = root.inset + (root.vertical ? lens.point.position.y : lens.point.position.x);
        }
        onPointChanged: sample()
    }
    property Item lastHoveredButton: null
    property bool buttonHovered: false
    property bool contextMenuPending: false
    property Item contextMenuSourceButton: null
    property var pendingContextMenuModel: []
    property real contextMenuAnchorX: 0
    property real contextMenuAnchorY: 0
    property real contextMenuAnchorWidth: 1
    property real contextMenuAnchorHeight: 1
    readonly property bool contextMenuOpen: contextMenuPending || dockContextMenu.active
    readonly property bool requestDockShow: contextMenuOpen || dragActive
    property bool _suppressNextClick: false

    // A menu owns a separate Wayland surface. Losing the layer's input,
    // switching edges or locking must also retire its outside-click backdrop.
    onAcceptsInputChanged: if (!root.acceptsInput) root.cancelInteraction()
    onDockPositionChanged: root.cancelInteraction()

    function cancelInteraction() {
        if (root.pressTarget)
            root.unprime(root.pressTarget);
        if (root.dragActive)
            root.cancelDrag();
        if (root.contextMenuPending || dockContextMenu?.active)
            root.closeContextMenu(true);
        root.buttonHovered = false;
        root.lastHoveredButton = null;
    }

    function requestContextMenu(button, model) {
        if (!root.acceptsInput || !button || dragActive)
            return;
        const anchorPoint = button.mapToItem(root, 0, 0);
        contextMenuAnchorX = anchorPoint.x;
        contextMenuAnchorY = anchorPoint.y;
        contextMenuAnchorWidth = Math.max(1, button.width);
        contextMenuAnchorHeight = Math.max(1, button.height);
        contextMenuSourceButton = button;
        pendingContextMenuModel = model ?? [];
        contextMenuPending = true;

        if (dockContextMenu.active)
            dockContextMenu.active = false;

        Qt.callLater(root._openPendingContextMenu);
    }

    function _openPendingContextMenu() {
        if (!root.acceptsInput || !contextMenuPending || dragActive || !contextMenuSourceButton) {
            contextMenuPending = false;
            pendingContextMenuModel = [];
            contextMenuSourceButton = null;
            return;
        }
        dockContextMenu.model = pendingContextMenuModel;
        dockContextMenu.requestOpen();
        contextMenuPending = false;
        Qt.callLater(() => {
            if (dockContextMenu?.active)
                dockContextMenu.updateAnchor();
        });
    }

    function closeContextMenu(immediate) {
        contextMenuPending = false;
        pendingContextMenuModel = [];
        contextMenuSourceButton = null;
        if (!dockContextMenu.active)
            return;
        if (immediate)
            dockContextMenu.active = false;
        else
            dockContextMenu.close();
    }

    Layout.fillHeight: !vertical
    Layout.fillWidth: vertical
    implicitWidth: root.vertical ? DockService.slotSize : root.totalSpan
    implicitHeight: root.vertical ? root.totalSpan : DockService.slotSize

    // Drag & Drop state
    readonly property bool dragEnabled: DockService.enableDragReorder
    property bool dragActive: false
    // The model is replaced on reorder. A changed shelf must not reinterpret
    // a gesture's numeric drop target as a different app.
    property var dragItems: null
    function abortGesture() {
        if (root.pressTarget)
            root.unprime(root.pressTarget);
        if (root.dragActive)
            root.cancelDrag();
    }
    onDragEnabledChanged: if (!root.dragEnabled) root.abortGesture()
    onAvailableSpanChanged: if (root.dragActive) root.abortGesture()
    Connections {
        target: DockService
        enabled: root.dragActive || !!root.pressTarget
        function onDockItemsChanged() { root.abortGesture(); }
    }
    property int dragIndex: -1
    property int dropTargetIndex: -1
    property string dragKey: ""
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragCurrentX: 0
    property real dragCurrentY: 0

    property bool dropSettlingActive: false
    readonly property real dragThreshold: 14
    property Item pressTarget: null

    // A gesture owns the only hold clock for this list, regardless of how
    // many apps are pinned. Losing the grab cancels instead of saving a move.
    Timer {
        id: hold
        interval: 160
        repeat: false
    }

    function unprime(button) {
        if (root.pressTarget === button) {
            hold.stop();
            root.pressTarget = null;
        }
    }

    function getDragDisplacement(itemIndex) {
        if (!dragActive || root.visiting || dragIndex < 0 || dropTargetIndex < 0)
            return 0;
        if (itemIndex === dragIndex)
            return 0;

        const draggedItem = listView.itemAtIndex(dragIndex);
        const step = draggedItem ? (vertical ? draggedItem.height : draggedItem.width) + listView.spacing : 52 + listView.spacing;

        if (dragIndex < dropTargetIndex) {
            if (itemIndex > dragIndex && itemIndex <= dropTargetIndex)
                return -step;
        } else if (dragIndex > dropTargetIndex) {
            if (itemIndex >= dropTargetIndex && itemIndex < dragIndex)
                return step;
        }
        return 0;
    }

    function startDrag(index, key, listX, listY) {
        const items = root.pageItems ?? DockService.dockItems;
        if (!root.acceptsInput || !dragEnabled || items[index]?.key !== key)
            return;
        closeContextMenu(true);

        if (root.overflow)
            root.forceActiveFocus(Qt.MouseFocusReason);
        root.dragItems = items;
        dragIndex = index;
        dragKey = key;
        dragStartX = listX;
        dragStartY = listY;
        dragCurrentX = listX;
        dragCurrentY = listY;
        dropTargetIndex = index;
        dragActive = true;
    }

    function updateDrag(listX, listY) {
        if (!dragActive || dragIndex < 0)
            return;
        dragCurrentX = listX;
        dragCurrentY = listY;

        const view = root.visiting ? pager.item.preview : listView;
        const local = view ? root.mapToItem(view, listX, listY) : null;
        if (!view || !view.contains(local)) {
            dropTargetIndex = -1;
            return;
        }
        const items = root.visiting ? pager.item.current.items : root.dragItems;
        const count = items.length;
        if (count === 0)
            return;

        let bestIndex = -1;
        let bestDist = Infinity;
        for (let i = 0; i < count; i++) {
            const item = view.itemAtIndex(i);
            if (!item)
                continue;
            // A ListView's origin can move when leading delegates change.
            // Mouse samples and the lens are both in viewport coordinates.
            const midX = item.x + item.width / 2 - view.contentX;
            const midY = item.y + item.height / 2 - view.contentY;
            const dist = vertical ? Math.abs(local.y - midY) : Math.abs(local.x - midX);
            if (dist < bestDist) {
                bestDist = dist;
                bestIndex = i;
            }
        }

        if (bestIndex < 0) {
            dropTargetIndex = -1;
            return;
        }
        if (items[bestIndex].isSeparator) {
            const movingForward = root.visiting ? pager.item.index > pager.item.origin
                : vertical ? (listY > dragStartY) : (listX > dragStartX);
            if (movingForward && bestIndex + 1 < count)
                bestIndex++;
            else if (!movingForward && bestIndex - 1 >= 0)
                bestIndex--;
        }
        // Pinned apps can only be reordered within the pinned group. The
        // reverse trip is valid and pins a running app at the drop position.
        dropTargetIndex = root.dragItems[dragIndex].pinned && !items[bestIndex].pinned ? -1 : bestIndex;
    }

    function endDrag() {
        if (!dragActive)
            return;
        const fromItem = root.dragItems[dragIndex];
        const toItem = (root.visiting ? pager.item.current.items : root.dragItems)[dropTargetIndex];

        dropSettlingActive = true;
        const commit = root.acceptsInput && root.dragEnabled && root.dragItems === (root.pageItems ?? DockService.dockItems)
            && fromItem && fromItem.key === dragKey
            && toItem && !toItem.isSeparator && fromItem.key !== toItem.key;
        root.cancelDrag();
        if (commit && DockService.reorderApps(fromItem.key, toItem.key) && pager.item)
            pager.item.revealKey(fromItem.key);
        Qt.callLater(root.finishDrop);
    }

    function finishDrop() {
        root.dropSettlingActive = false;
    }

    function allowClicks() {
        root._suppressNextClick = false;
    }

    function cancelDrag() {
        dragActive = false;
        root.dragItems = null;
        dragIndex = -1;
        dropTargetIndex = -1;
        dragKey = "";
        dragStartX = 0;
        dragStartY = 0;
        dragCurrentX = 0;
        dragCurrentY = 0;
    }

    ListView {
        id: listView
        spacing: root.itemGap
        orientation: root.vertical ? ListView.Vertical : ListView.Horizontal
        // An axis swap must not leave the old cross-axis anchor size on the
        // scrolling axis. That hides every item after the first one in Qt.
        anchors.centerIn: parent
        width: root.vertical ? root.width : root.appSpan
        height: root.vertical ? root.appSpan : root.height
        interactive: false

        readonly property bool _animOk: M3Motion.activeFor(root) && !root.dragActive && !root.overflow

        add: Transition {
            enabled: listView._animOk
            M3.EffectsAnim {
                speed: M3Motion.fast
                property: "opacity"
                from: 0
                to: 1
            }
        }
        remove: Transition {
            enabled: listView._animOk
            M3.EffectsAnim {
                speed: M3Motion.fast
                property: "opacity"
                to: 0
            }
        }
        displaced: Transition {}
        addDisplaced: Transition {}
        removeDisplaced: Transition {}
        move: Transition {}
        moveDisplaced: Transition {}

        model: ScriptModel {
            objectProp: "key"
            values: root.modelActive ? (root.pageItems ?? DockService.dockItems) : []
        }

        delegate: DockAppButton {
            id: dockDelegate
            required property var modelData
            required property int index

            appToplevel: modelData
            appListRoot: root
            visible: !root.visiting || dockDelegate.isBeingDragged
            enabled: root.acceptsInput && !dockDelegate.isSeparator
            dockPosition: root.dockPosition
            slotPitch: dockDelegate.slotSize + listView.spacing
            lensOffset: {
                if (!root.lensActive || root.engagement <= 0 || dockDelegate.isSeparator)
                    return 0;
                const center = root.vertical ? y + height / 2 - listView.contentY : x + width / 2 - listView.contentX;
                return Math.max(-2, Math.min(2, (root.pointerAxis - root.inset - center) / dockDelegate.slotPitch));
            }
            proximity: {
                if (!root.lensActive || root.engagement <= 0 || dockDelegate.isSeparator)
                    return 0;
                const unit = 1 - Math.abs(dockDelegate.lensOffset) / 2;
                return unit * unit * (3 - 2 * unit) * Math.min(1, root.engagement);
            }

            anchors.verticalCenter: !root.vertical ? parent?.verticalCenter : undefined
            anchors.horizontalCenter: root.vertical ? parent?.horizontalCenter : undefined

            dragging: isBeingDragged
            readonly property bool isBeingDragged: root.dragActive && root.dragIndex === index
            readonly property bool isDropTarget: root.dragActive && !root.visiting && root.dropTargetIndex === index && root.dragIndex !== index
            readonly property real dragDisplacement: root.getDragDisplacement(index)

            property real _dragOffsetX: isBeingDragged ? (root.dragCurrentX - root.dragStartX) : 0
            property real _dragOffsetY: isBeingDragged ? (root.dragCurrentY - root.dragStartY) : 0

            transform: Translate {
                x: root.vertical ? 0 : dockDelegate.isBeingDragged ? dockDelegate._dragOffsetX : dockDelegate.dragDisplacement
                y: root.vertical ? (dockDelegate.isBeingDragged ? dockDelegate._dragOffsetY : dockDelegate.dragDisplacement) : 0

                Behavior on x {
                    enabled: root.spatial && !root.dropSettlingActive && !dockDelegate.isBeingDragged
                    M3.SpatialAnim {
                        speed: M3Motion.normal
                    }
                }
                Behavior on y {
                    enabled: root.spatial && !root.dropSettlingActive && !dockDelegate.isBeingDragged
                    M3.SpatialAnim {
                        speed: M3Motion.normal
                    }
                }
            }

            z: isBeingDragged ? 100 : 0
            opacity: isBeingDragged ? 0.8 : (root.dragActive ? 0.85 : 1.0)

            Behavior on opacity {
                enabled: M3Motion.activeFor(root)
                M3.EffectsAnim {
                    speed: M3Motion.fast
                }
            }

            Rectangle {
                visible: dockDelegate.isDropTarget && !dockDelegate.isSeparator
                z: 50
                readonly property bool forward: root.dragIndex >= 0 && root.dragIndex < root.dropTargetIndex
                width: root.vertical ? (parent.width * 0.55) : 3
                height: root.vertical ? 3 : (parent.height * 0.55)
                radius: Math.min(width, height) / 2
                x: root.vertical ? (parent.width - width) / 2 : (forward ? parent.width + (listView.spacing - width) / 2 : -(listView.spacing + width) / 2)
                y: root.vertical ? (forward ? parent.height + (listView.spacing - height) / 2 : -(listView.spacing + height) / 2) : (parent.height - height) / 2
                color: M3Tokens.color.m3primary
                opacity: dockDelegate.isDropTarget ? 0.9 : 0
            }

            property real _pressMouseX: 0
            property real _pressMouseY: 0
            property bool _longPressTriggered: false

            onPointerDown: event => {
                if (!root.dragEnabled || dockDelegate.isSeparator)
                    return;
                _longPressTriggered = false;
                _pressMouseX = event.x;
                _pressMouseY = event.y;
                root.pressTarget = dockDelegate;
                hold.restart();
            }

            onPointerMoved: event => {
                if (!dockDelegate.down || root.pressTarget !== dockDelegate)
                    return;
                if (!root.dragActive) {
                    const dx = event.x - _pressMouseX;
                    const dy = event.y - _pressMouseY;
                    if (dx * dx + dy * dy <= root.dragThreshold * root.dragThreshold)
                        return;
                    if (hold.running) {
                        root.unprime(dockDelegate);
                        return;
                    }
                    const start = dockDelegate.mapToItem(root, _pressMouseX, _pressMouseY);
                    root.startDrag(dockDelegate.index, dockDelegate.appKey, start.x, start.y);
                    _longPressTriggered = root.dragActive;
                }
                if (root.dragActive && root.dragIndex === dockDelegate.index) {
                    const listPos = dockDelegate.mapToItem(root, event.x, event.y);
                    root.updateDrag(listPos.x, listPos.y);
                }
            }

            onPointerUp: event => {
                root.unprime(dockDelegate);
                if (_longPressTriggered) {
                    _longPressTriggered = false;
                    root._suppressNextClick = true;
                    Qt.callLater(root.allowClicks);
                    if (root.dragActive) {
                        const point = dockDelegate.mapToItem(root, event.x, event.y);
                        root.updateDrag(point.x, point.y);
                        root.endDrag();
                    }
                }
            }

            onPointerCanceled: {
                root.unprime(dockDelegate);
                if (_longPressTriggered && root.dragActive)
                    root.cancelDrag();
                _longPressTriggered = false;
            }
        }
    }

    Item {
        id: contextMenuAnchor
        x: root.contextMenuAnchorX
        y: root.contextMenuAnchorY
        width: root.contextMenuAnchorWidth
        height: root.contextMenuAnchorHeight
    }

    DockContextMenu {
        id: dockContextMenu
        anchorItem: contextMenuAnchor
        anchorHovered: root.contextMenuSourceButton?.buttonHovered ?? false
        onActiveChanged: {
            if (!active && !root.contextMenuPending) {
                root.pendingContextMenuModel = [];
                root.contextMenuSourceButton = null;
                dockContextMenu.model = [];
            }
        }
    }
}
