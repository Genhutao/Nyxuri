pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3
import "."

// Only constructed when the active edge cannot fit all applications.
// Pages own whole slots. The separator never becomes a page by itself.
Item {
    id: root

    required property Item owner
    required property var entries
    required property bool vertical
    required property real availableSpan
    required property real gap
    signal changing()

    readonly property int slot: DockService.slotSize
    readonly property real control: Math.max(0, Math.min(M3Tokens.dp(36), Math.floor((root.availableSpan - root.slot) / 2)))
    readonly property var pages: {
        const limit = Math.max(root.slot, root.availableSpan - 2 * root.control);
        const result = [];
        let items = [], span = 0, divider = null;
        for (const item of root.entries) {
            if (item.isSeparator) {
                divider = item;
                continue;
            }
            const extra = root.gap + (divider ? M3Tokens.spacing.small + root.gap : 0);
            if (items.length && span + extra + root.slot > limit) {
                result.push({items, span});
                items = [];
                span = 0;
            }
            if (items.length) {
                span += extra;
                if (divider)
                    items.push(divider);
            }
            items.push(item);
            span += root.slot;
            divider = null;
        }
        result.push({items, span});
        return result;
    }
    readonly property real shelfSpan: root.pages.reduce((w, page) => Math.max(w, page.span), 0) + 2 * root.control
    readonly property int count: root.pages.length
    property int index: 0
    property int origin: -1
    readonly property var current: root.pages[Math.min(index, count - 1)]
    // Keep the source page mounted until release. Swapping ScriptModel here
    // would destroy the pressed delegate and lose the native pointer grab.
    readonly property var mounted: root.origin >= 0 ? root.pages[Math.min(root.origin, count - 1)] : root.current
    readonly property var pageItems: mounted.items
    readonly property real pageSpan: mounted.span
    readonly property int focusedPage: {
        const focused = DockService.focusedWindowId;
        if (focused < 0)
            return -1;
        const windows = root.owner.toplevelsByKey;
        return root.pages.findIndex(page => page.items.some(item =>
            windows[item.key]?.some(win => Number(win.id) === focused)));
    }
    onFocusedPageChanged: {
        if (root.focusedPage >= 0 && !root.dragging && !root.owner.buttonHovered
                && !root.owner.keyboardActive && !root.owner.activeFocus && !root.owner.contextMenuOpen
                && !root.owner.pressTarget && !previous?.buttonHovered && !next?.buttonHovered)
            root.index = root.focusedPage;
    }
    readonly property bool dragging: root.owner.dragActive
    readonly property bool visiting: root.dragging && root.origin >= 0 && root.origin !== root.index
    readonly property Item preview: destination.item
    readonly property int hoverSide: {
        if (!root.dragging || !root.enabled || !root.contains(Qt.point(root.owner.dragCurrentX, root.owner.dragCurrentY)))
            return 0;
        const axis = root.vertical ? root.owner.dragCurrentY : root.owner.dragCurrentX;
        if (axis < root.control)
            return -1;
        return axis >= (root.vertical ? root.height : root.width) - root.control ? 1 : 0;
    }
    onHoverSideChanged: {
        dwell.stop();
        if (root.hoverSide && root.index + root.hoverSide >= 0 && root.index + root.hoverSide < root.count)
            dwell.start();
    }
    onDraggingChanged: {
        if (root.dragging) {
            root.origin = root.index;
        } else if (root.origin >= 0) {
            root.index = Math.min(root.origin, root.count - 1);
            root.origin = -1;
        }
    }

    // One turn per edge entry. Resting on the arrow never polls or skips
    // another page. The actual reorder is still owned by release on an app.
    Timer {
        id: dwell
        interval: Math.round(Qt.styleHints.mousePressAndHoldInterval / 2)
        onTriggered: if (root.dragging && root.hoverSide) root.step(root.hoverSide, true)
    }

    Loader {
        id: destination
        anchors.centerIn: parent
        width: root.vertical ? root.width : root.current.span
        height: root.vertical ? root.current.span : root.height
        active: root.visiting
        enabled: false
        sourceComponent: ListView {
            orientation: root.vertical ? ListView.Vertical : ListView.Horizontal
            spacing: root.gap
            interactive: false
            model: root.current.items
            delegate: DockAppButton {
                id: nextApp
                required property int index
                required property var modelData
                appListRoot: root.owner
                appToplevel: nextApp.modelData
                dockPosition: root.owner.dockPosition
                Accessible.ignored: true
                anchors.verticalCenter: !root.vertical ? parent?.verticalCenter : undefined
                anchors.horizontalCenter: root.vertical ? parent?.horizontalCenter : undefined

                // Open the insertion slot without moving the hit geometry.
                // The app pushed off this page fades inside its original slot.
                readonly property real shift: {
                    const to = root.owner.dropTargetIndex;
                    if (to < 0)
                        return 0;
                    if (root.index > root.origin)
                        return nextApp.index <= to ? -(root.slot + root.gap) : 0;
                    return nextApp.index >= to ? root.slot + root.gap : 0;
                }
                readonly property real start: (root.vertical ? y : x) + nextApp.shift
                readonly property bool outside: nextApp.start < 0
                    || nextApp.start + (root.vertical ? height : width) > root.current.span
                opacity: nextApp.outside ? 0 : 0.8
                property real offset: nextApp.outside ? 0 : nextApp.shift
                transform: Translate {
                    x: root.vertical ? 0 : nextApp.offset
                    y: root.vertical ? nextApp.offset : 0
                }
                Behavior on offset {
                    enabled: root.animate
                    M3.SpatialAnim { speed: M3Motion.fast; schemeOverride: "standard" }
                }
                Behavior on opacity {
                    enabled: root.animate
                    M3.EffectsAnim { speed: M3Motion.fast }
                }
            }
        }
    }
    readonly property bool turning: settle.running
    readonly property real turn: M3Motion.turnPose(turnPhase, initialTurn, turnTarget)
    property real initialTurn: 0
    property real turnTarget: 1
    property real turnPhase: 1
    readonly property bool animate: M3Motion.travelEnabled && M3Motion.activeFor(root)
    onCountChanged: if (index >= count) index = count - 1
    onAnimateChanged: if (!root.animate && settle) {
        settle.stop();
        root.turnPhase = 1;
    }

    function revealKey(key) {
        const page = root.pages.findIndex(group => group.items.some(item => item.key === key));
        if (page >= 0)
            root.index = page;
    }

    function step(by, fromDrag) {
        const next = Math.max(0, Math.min(root.count - 1, root.index + by));
        if (!root.enabled || root.index === next || (!fromDrag && (root.dragging || root.owner.pressTarget)))
            return false;
        root.changing();
        root.index = next;
        root.owner.dropTargetIndex = -1;
        if (root.animate) {
            settle.stop();
            root.initialTurn = root.turn;
            root.turnTarget = by > 0 ? 1 : -1;
            root.turnPhase = 0;
            settle.start();
        }
        return true;
    }

    // Only the icon artwork turns. Arrows, app buttons and popup anchors
    // remain aligned to their real click and touch coordinates.
    M3.EffectsAnim {
        id: settle
        target: root
        property: "turnPhase"
        duration: M3Motion.scaledDuration(M3Motion.spatialSpec(M3Motion.fast).duration)
        easing.bezierCurve: M3Motion.linearClock
        from: 0
        to: 1
    }

    WheelHandler {
        enabled: root.enabled && !root.dragging && !root.owner.pressTarget
        target: null
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real accumulated: 0
        onWheel: event => {
            if (event.phase === Qt.ScrollBegin)
                accumulated = 0;
            accumulated += event.angleDelta.y || event.angleDelta.x;
            if (Math.abs(accumulated) >= 120) {
                root.step(accumulated > 0 ? -1 : 1);
                accumulated %= 120;
            }
        }
    }

    component Arrow: DockButton {
        id: arrow

        required property bool forward
        readonly property bool pointsToActive: root.focusedPage >= 0
            && (arrow.forward ? root.focusedPage > root.index : root.focusedPage < root.index)
        visible: root.control > 0
        width: root.vertical ? root.width : root.control
        height: root.vertical ? root.control : root.height
        x: root.vertical || !forward ? 0 : root.width - width
        y: !root.vertical || !forward ? 0 : root.height - height
        enabled: forward ? root.index + 1 < root.count : root.index > 0
        dragging: root.hoverSide === (arrow.forward ? 1 : -1)
        accessibleName: (forward ? I18n.tr("Next page") : I18n.tr("Previous page"))
            + "  " + (root.index + 1) + " / " + root.count
        onClicked: {
            root.owner.forceActiveFocus(Qt.MouseFocusReason);
            root.step(arrow.forward ? 1 : -1);
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.vertical ? (arrow.forward ? "keyboard_arrow_down" : "keyboard_arrow_up")
                                : (arrow.forward ? "chevron_right" : "chevron_left")
            iconSize: Math.max(1, Math.min(root.control, M3Tokens.size.iconM))
            color: arrow.pointsToActive ? M3Tokens.color.m3primary
                : arrow.enabled ? M3Tokens.color.m3onSurface : M3Tokens.color.m3outlineVariant
        }
    }
    Arrow { id: previous; forward: false }
    Arrow { id: next; forward: true }
}
