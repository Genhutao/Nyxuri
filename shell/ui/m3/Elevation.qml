import QtQuick
import QtQuick.Effects
import qs.commons

// Canonical M3 Elevation shadow primitive (Level 0–5).
// Uses Qt6 native GPU-accelerated RectangularShadow (zero FBO, cached).
// Software surfaces retain their tonal elevation without loading a GPU-only shadow.
Loader {
    id: root

    property int level: 0
    property real radius: 0
    property color shadowColor: M3Tokens.color.m3shadow
    property real bias: 0

    readonly property var _spec: M3Tokens.shadowSpec(root.level)
    // Move the existing cached shadow as a unit. Never regenerate the blur
    // texture or change the host's geometry during a projection change.
    readonly property real _lift: root.active && M3Motion.detailActiveFor(root)
        ? Math.min(2.5, 0.5 * M3Tokens.dp(root._spec.offsetY)) * M3Motion.spatialAmount : 0

    enabled: false

    active: root.level > 0 && root.visible && root.width > 0 && root.height > 0 && root.GraphicsInfo.api !== GraphicsInfo.Software
    sourceComponent: RectangularShadow {
        width: root.width
        height: root.height
        x: -root._lift * root.bias
        y: root._lift
        radius: Math.max(0, Math.min(root.radius, Math.min(width, height) / 2))
        blur: M3Tokens.dp(root._spec.blur)
        offset: Qt.vector2d(0, M3Tokens.dp(root._spec.offsetY))
        spread: root._spec.spread
        color: Qt.alpha(root.shadowColor, root._spec.opacity)
        cached: true
    }
}
