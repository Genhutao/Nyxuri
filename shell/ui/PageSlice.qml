pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
// Complementary live clips on one moving face. Children retain the full
// viewport size throughout the wipe. No per-frame relayout or GPU snapshot.
Item {
    id: root

    default property alias content: body.data
    property real portion: 1
    // A requested asynchronous Loader can prepare its Canvas while clipped
    // out. It cannot affect input, layout or pixels during preparation.
    property bool warming: false
    property bool vertical: false
    property bool fromEnd: true
    readonly property real span: root.vertical ? height : width
    readonly property real revealed: root.portion <= 0 ? 0 : root.portion >= 1 ? span : Math.max(0,
        root.fromEnd ? span - Math.round(span * (1 - root.portion)) : Math.round(span * root.portion))
    readonly property bool partial: revealed > 0 && revealed < span

    Item {
        id: region

        x: !root.vertical && root.fromEnd ? root.span - root.revealed : 0
        y: root.vertical && root.fromEnd ? root.span - root.revealed : 0
        width: root.vertical ? root.width : root.revealed
        height: root.vertical ? root.revealed : root.height
        visible: root.revealed > 0 || root.warming
        opacity: root.revealed > 0 ? 1 : 0
        enabled: root.revealed > 0
        clip: root.partial

        Item {
            id: body
            x: -region.x
            y: -region.y
            width: root.width
            height: root.height
        }

        // A short falloff on each side of the shared edge separates the two
        // text runs. Its alpha and its footprint both vanish at the ends.
        Loader {
            active: root.partial
            enabled: false
            readonly property real extent: Math.min(root.revealed, M3Tokens.dp(28))
            width: root.vertical ? parent.width : extent
            height: root.vertical ? extent : parent.height
            x: root.vertical || root.fromEnd ? 0 : parent.width - width
            y: !root.vertical || root.fromEnd ? 0 : parent.height - height
            sourceComponent: Rectangle {
                readonly property color edge: Qt.alpha(M3Tokens.color.m3primary, 0.26 * Math.sin(Math.PI * root.portion))
                readonly property color clear: Qt.alpha(edge, 0)
                id: light
                gradient: Gradient {
                    orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
                    GradientStop { position: 0; color: root.fromEnd ? light.edge : light.clear }
                    GradientStop { position: 1; color: root.fromEnd ? light.clear : light.edge }
                }
            }
        }
    }
}
