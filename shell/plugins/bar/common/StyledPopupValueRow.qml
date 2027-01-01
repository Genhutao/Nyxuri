// Fork & Trim: end4-pC modules/ii/bar/StyledPopupValueRow.qml
// SPDX-License-Identifier: GPL-3.0-or-later

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.services

GridLayout {
    id: root
    property real textScale: M3Tokens.fontScale
    property real glyphScale: 1
    required property string icon
    required property string label
    required property string value
    required property real rowWidth
    readonly property bool hasValue: root.value !== ""
    readonly property bool stacked: root.rowWidth < symbol.implicitWidth + caption.implicitWidth + field.implicitWidth + columnSpacing * 2
    columns: 3
    columnSpacing: 4
    rowSpacing: 2

    MaterialSymbol {
        id: symbol
        text: root.icon
        color: Appearance.colors.colOnSurfaceVariant
        iconSize: M3Tokens.dp(16) * root.glyphScale
    }
    StyledText {
        id: caption
        text: root.label
        Layout.columnSpan: root.stacked ? 2 : 1
        Layout.fillWidth: root.stacked
        Layout.minimumWidth: 0
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * root.textScale
        color: Appearance.colors.colOnSurfaceVariant
    }
    StyledText {
        id: field
        Layout.columnSpan: root.stacked ? 3 : 1
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        textFormat: Text.PlainText
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: Math.min(font.pixelSize, M3Tokens.type.baseline.bodySmall.size)
        elide: Text.ElideMiddle
        font.pixelSize: M3Tokens.type.baseline.bodyMedium.size * root.textScale
        horizontalAlignment: root.stacked ? Text.AlignLeft : Text.AlignRight
        visible: root.hasValue
        color: Appearance.colors.colOnSurfaceVariant
        text: root.value
    }
}
