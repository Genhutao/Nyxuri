pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import "QuickSettingsLayout.js" as LayoutMath

Item {
    id: root

    required property var panel
    required property var toggles
    readonly property real gap: M3Tokens.spacing.small
    readonly property real tileHeight: Math.max(M3Tokens.size.touchTarget, M3Tokens.size.controlM,
                                               M3Tokens.scaledSize(38) + M3Tokens.padding.medium)
    readonly property real pairWidth: M3Tokens.size.touchTarget + M3Tokens.padding.medium + M3Tokens.scaledSize(76)
    readonly property var cells: LayoutMath.tiles(root.toggles, width, gap, tileHeight, pairWidth)

    implicitHeight: cells.length ? cells[cells.length - 1].y + tileHeight : 0

    function navigate(from, dx, dy) {
        let next = LayoutMath.neighbor(root.cells, from, dx, dy);
        while (next >= 0) {
            const candidate = tiles.itemAt(next);
            if (candidate && candidate.focusMain())
                return;
            next = LayoutMath.neighbor(root.cells, next, dx, dy);
        }
    }

    // Bind delegates to fixed slots. A resize, a reordered model or a
    // connection's new display name must not rebuild the whole grid.
    Repeater {
        id: tiles

        model: root.toggles.length

        QuickToggleButton {
            id: tile

            required property int index
            readonly property var toggle: root.toggles[index]
            readonly property string kind: toggle ? toggle.type : ""
            readonly property var cell: root.cells[index]

            x: cell ? cell.x : 0
            y: cell ? cell.y : 0
            width: cell ? cell.width : 0
            height: root.tileHeight
            title: root.panel.titleForType(kind)
            subtitle: root.panel.subtitleForType(kind)
            iconName: root.panel.iconForType(kind)
            toggled: root.panel.toggledForType(kind)
            available: root.panel.availableForType(kind)
            busy: root.panel.busyForType(kind)
            expanded: !!toggle && toggle.size === 2
            hasAltAction: root.panel.hasAltActionForType(kind)

            onTriggered: root.panel.triggerType(kind)
            onAltTriggered: root.panel.altType(kind)
            onNavigate: (dx, dy) => root.navigate(tile.index, dx, dy)
        }
    }
}
