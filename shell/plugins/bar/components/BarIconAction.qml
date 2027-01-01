pragma ComponentBehavior: Bound
import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

BarAction {
    id: root

    required property string icon
    required property color ink
    required property real iconSize

    stateLayerColor: root.ink
    motionGlyph: glyph

    MaterialSymbol {
        id: glyph
        anchors.centerIn: parent
        text: root.icon
        color: root.ink
        fill: 1
        iconSize: Math.min(root.iconSize, root.width, root.height)
        scale: root.motionAllowed ? root.renderedSymbolScale : 1
        Behavior on color {
            enabled: root.motionAllowed
            M3.ColorAnim { speed: M3Motion.fast }
        }
    }
}
