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
    property bool _shaderError: false
    readonly property bool lit: root.partial && root.width > 0 && root.height > 0
        && M3Motion.detailActiveFor(root) && M3Motion.spatialAmount > 0
    readonly property bool dissolving: root.lit && M3Motion.detailMotion === "expressive" && !root._shaderError
        && GraphicsInfo.api !== GraphicsInfo.Unknown && GraphicsInfo.api !== GraphicsInfo.Software
        && GraphicsInfo.api !== GraphicsInfo.Null && GraphicsInfo.api !== GraphicsInfo.OpenVG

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
            id: seam
            active: root.lit
            enabled: false
            readonly property real extent: Math.min(root.revealed, M3Tokens.dp(root.dissolving ? 40 : 28))
            width: root.vertical ? parent.width : extent
            height: root.vertical ? extent : parent.height
            x: root.vertical || root.fromEnd ? 0 : parent.width - width
            y: !root.vertical || root.fromEnd ? 0 : parent.height - height
            sourceComponent: root.dissolving ? dust : plain
        }

        // Both halves sample the same field in seam-local coordinates.
        // Nyxuri variant: the existing gradient slot also draws the grains.
        Component {
            id: dust
            ShaderEffect {
                readonly property vector4d frame: Qt.vector4d(width, height, root.vertical ? 1 : 0, M3Tokens.dp(16))
                readonly property vector4d phase: Qt.vector4d(root.fromEnd ? root.portion : 1 - root.portion,
                    M3Tokens.dp(40) / 40, Math.sin(Math.PI * root.portion) * Math.min(1, M3Motion.spatialAmount),
                    root.fromEnd ? 0 : seam.extent)
                readonly property color primary: M3Tokens.color.m3primary
                readonly property color accent: M3Tokens.color.m3tertiary
                fragmentShader: Qt.resolvedUrl("shaders/qsb/transfer.frag.qsb")
                onStatusChanged: if (status === ShaderEffect.Error) root._shaderError = true
            }
        }

        Component {
            id: plain
            Rectangle {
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
