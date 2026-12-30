import QtQuick
import qs.commons
import qs.ui
import qs.ui.m3 as M3

Rectangle {
    id: root

    required property int number
    required property bool selectable

    implicitWidth: M3Tokens.size.controlXS
    implicitHeight: implicitWidth
    radius: M3Tokens.shape.full
    color: number ? M3Tokens.color.m3primary : M3Tokens.color.m3surfaceContainer
    border.width: M3Tokens.size.divider
    border.color: number ? color : M3Tokens.color.m3outlineVariant

    MaterialSymbol {
        anchors.centerIn: parent
        visible: !root.number
        text: root.selectable ? "add" : "block"
        iconSize: M3Tokens.size.iconS
        color: M3Tokens.color.m3onSurfaceVariant
    }

    M3.Label {
        anchors.centerIn: parent
        visible: !!root.number
        text: String(root.number)
        fontKind: "numeric"
        role: "labelMedium"
        emphasized: true
        color: M3Tokens.color.m3onPrimary
    }
}
