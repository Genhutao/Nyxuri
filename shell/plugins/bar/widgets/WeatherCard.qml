import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services

Rectangle {
    id: root
    property real textScale: M3Tokens.fontScale
    property real glyphScale: 1
    radius: Appearance.rounding.small
    property color bgColor: Appearance.colors.colSurfaceContainerHigh
    property color fgColor: Appearance.colors.colOnSurfaceVariant
    color: root.bgColor
    implicitWidth: columnLayout.implicitWidth + 14 * 2
    implicitHeight: columnLayout.implicitHeight + 10 * 2
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    property alias title: title.text
    property alias value: value.text
    property alias symbol: symbol.text

    ColumnLayout {
        id: columnLayout
        anchors {
            fill: parent
            margins: 10
        }
        spacing: -4

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                id: title
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: M3Tokens.type.baseline.bodySmall.size * root.textScale
                color: root.fgColor
            }

            MaterialSymbol {
                id: symbol
                Layout.alignment: Qt.AlignRight
                fill: 0
                iconSize: M3Tokens.dp(16) * root.glyphScale
                color: root.fgColor
            }
        }

        StyledText {
            id: value
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            textFormat: Text.PlainText
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Math.min(font.pixelSize, M3Tokens.type.baseline.bodySmall.size)
            elide: Text.ElideRight
            font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * root.textScale
            color: root.fgColor
            opacity: 0.6
        }
    }
}
