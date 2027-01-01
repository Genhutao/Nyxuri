import QtQuick
import qs.commons
import qs.ui

Item {
    id: root

    property bool month: false
    property int day: 1
    property int monthNumber: 1
    property real targetSize: 64

    width: root.targetSize
    height: width

    MaterialShapeCanvas {
        anchors.centerIn: parent
        implicitSize: root.targetSize
        shape: root.month ? MaterialShapeCanvas.Shape.Pill : MaterialShapeCanvas.Shape.Pentagon
        color: root.month ? Appearance.colors.colSecondaryContainer : Appearance.colors.colTertiaryContainer
    }

    Text {
        anchors.centerIn: parent
        width: parent.width * 0.76
        height: parent.height * 0.76
        fontSizeMode: Text.Fit
        minimumPixelSize: 10
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        renderType: Fonts.renderType
        font.hintingPreference: Fonts.hintingPreference
        text: root.month ? String(root.monthNumber).padStart(2, "0") : root.day
        color: root.month ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnTertiaryContainer
        font.family: Fonts.expressive
        font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.headlineMedium.size)
        font.weight: Font.Black
    }
}
