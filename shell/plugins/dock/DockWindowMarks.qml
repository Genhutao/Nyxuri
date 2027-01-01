pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui.m3 as M3

// One track for all Dock styles. Window order stays stable while focus moves.
// The fifth mark also represents any extra windows. A hollow mark means the
// launch was accepted but has not produced a window yet.
Item {
    id: root

    required property string edge
    required property bool panel
    required property bool appIsActive
    required property int windowCount
    required property int focusedWindowIndex
    required property bool smartIndicator
    required property bool showAllDots
    required property bool pending

    readonly property bool vertical: root.edge === "left" || root.edge === "right"
    readonly property bool waiting: root.pending && root.windowCount === 0
    readonly property int count: root.waiting ? 1 : Math.max(0, Math.min(root.windowCount, root.appIsActive || root.showAllDots ? 5 : 1))
    readonly property int marked: root.appIsActive && root.focusedWindowIndex >= 0 ? Math.min(root.focusedWindowIndex, root.count - 1) : -1
    readonly property int thickness: Math.min(4, M3Tokens.dp(4))
    readonly property real usable: Math.max(0, (root.vertical ? height : width) - 2 * M3Tokens.spacing.extraSmall - Math.max(0, count - 1) * track.spacing)
    readonly property real collapsed: Math.min(root.thickness, Math.floor(root.usable / Math.max(1, count)))
    readonly property real expanded: Math.max(root.collapsed, Math.min(M3Tokens.dp(root.panel ? 14 : 10),
        root.smartIndicator ? root.usable - Math.max(0, count - 1) * root.collapsed : Math.floor(root.usable / Math.max(1, count))))
    readonly property real inset: root.thickness / 2 + M3Tokens.size.divider
    readonly property real centerX: root.edge === "left" ? inset : root.edge === "right" ? width - inset : width / 2
    readonly property real centerY: root.edge === "top" ? inset : root.edge === "bottom" ? height - inset : height / 2

    Row {
        id: track
        x: root.centerX - width / 2
        y: root.centerY - height / 2
        rotation: root.vertical ? 90 : 0
        spacing: M3Tokens.dp(3)

        Repeater {
            model: root.count

            delegate: Rectangle {
                required property int index
                readonly property bool highlighted: root.appIsActive && (!root.smartIndicator || root.marked === index)
                width: root.waiting || highlighted ? root.expanded : root.collapsed
                height: root.thickness
                radius: Math.min(width, height) / 2
                color: root.waiting ? "transparent" : highlighted ? M3Tokens.color.m3primary : Qt.alpha(M3Tokens.color.m3onSurface, 0.55)
                border.width: root.waiting ? M3Tokens.size.divider : 0
                border.color: M3Tokens.color.m3tertiary

                Behavior on width {
                    enabled: M3Motion.detailActiveFor(root) && M3Motion.travelScale > 0
                    M3.SpatialAnim {
                        speed: M3Motion.fast
                        schemeOverride: "standard"
                    }
                }
                Behavior on color {
                    enabled: M3Motion.activeFor(root)
                    M3.ColorAnim { speed: M3Motion.fast }
                }
            }
        }
    }
}
