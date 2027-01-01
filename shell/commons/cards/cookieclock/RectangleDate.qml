import QtQuick
import qs.commons

Rectangle {
    id: root

    property int day: 1
    property color fillColor: "transparent"
    property color textColor: "transparent"

    width: 45
    height: 30
    radius: Appearance.rounding.small
    color: root.fillColor

    Text {
        anchors.centerIn: parent
        width: parent.width - 8
        height: parent.height - 4
        fontSizeMode: Text.Fit
        minimumPixelSize: 10
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        renderType: Fonts.renderType
        font.hintingPreference: Fonts.hintingPreference
        text: String(root.day).padStart(2, "0")
        color: ColorUtils.ensureReadable(root.textColor, root.fillColor)
        font.family: Fonts.expressive
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.titleLarge.size)
        font.weight: Font.Black
    }
}
