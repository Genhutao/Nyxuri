import QtQuick
import qs.commons
import qs.ui
import "./ShortcutKeySymbols.js" as KeySymbols

Rectangle {
    id: root

    property string keyText: ""
    readonly property bool superKey: ["super", "win"].indexOf(keyText.toLowerCase()) !== -1
    readonly property string symbol: KeySymbols.forKey(keyText)

    implicitWidth: Math.max(M3Tokens.dp(30), symbol.length > 0
        ? M3Tokens.size.controlXS : label.implicitWidth + M3Tokens.dp(14))
    implicitHeight: Math.max(M3Tokens.size.controlXS, label.visible ? label.implicitHeight + M3Tokens.dp(6) : 0)
    radius: M3Tokens.shape.extraSmall + (M3Tokens.cornerScale > 0 ? M3Tokens.size.divider : 0)
    color: Appearance.colors.colOnSurface
    Accessible.role: Accessible.StaticText
    Accessible.name: superKey ? "Super" : keyText

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.leftMargin: 1
        anchors.rightMargin: 1
        anchors.bottomMargin: 3
        radius: M3Tokens.innerRadius(root.radius, M3Tokens.size.divider)
        color: Appearance.m3colors.m3surfaceContainerLow

        Text {
            id: label
            anchors.centerIn: parent
            visible: root.symbol.length === 0
            text: root.superKey ? "Super" : root.keyText
            renderType: Fonts.renderType
            font.hintingPreference: Fonts.hintingPreference
            font.family: Fonts.mono
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.monoLarge)
            color: Appearance.colors.colOnSurface
        }

        MaterialSymbol {
            anchors.centerIn: parent
            visible: root.symbol.length > 0
            text: root.symbol
            iconSize: M3Tokens.size.iconS
            color: Appearance.colors.colOnSurface
        }
    }
}
