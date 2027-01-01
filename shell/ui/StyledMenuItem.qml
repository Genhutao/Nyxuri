import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3

MenuItem {
    id: root

    property string iconName: ""
    property string shortcutText: ""
    property bool destructive: false
    readonly property color foreground: !enabled ? Appearance.applyAlpha(Appearance.colors.colOnSurface, 0.38) : destructive ? Appearance.m3colors.m3error : Appearance.colors.colOnSurface

    implicitHeight: visible ? Math.max(M3Tokens.size.touchTarget, contentItem.implicitHeight + 2 * M3Tokens.padding.small) : 0
    leftPadding: M3Tokens.padding.medium
    rightPadding: M3Tokens.padding.medium
    topPadding: 0
    bottomPadding: 0
    hoverEnabled: true
    onPressed: {
        if (!root.visualFocus)
            highlight.startRipple(root.pressX, root.pressY);
    }
    indicator: null
    arrow: null

    background: Rectangle {
        radius: M3Tokens.innerRadius(M3Tokens.shape.medium, M3Tokens.padding.small)
        color: root.checked ? M3Tokens.color.m3secondaryContainer : "transparent"
        M3.StateLayer {
            id: highlight

            anchors.fill: parent
            color: root.foreground
            hovered: root.hovered || root.highlighted
            focused: root.visualFocus
            focusInset: true
            pressed: root.down
        }
    }

    contentItem: RowLayout {
        spacing: M3Tokens.spacing.medium
        MaterialSymbol {
            visible: root.iconName !== ""
            text: root.iconName
            iconSize: M3Tokens.size.iconS
            color: root.foreground
        }
        StyledText {
            Layout.fillWidth: true
            text: root.text
            textFormat: Text.PlainText
            font.family: Fonts.ui
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelLarge.size)
            font.weight: M3Tokens.type.baseline.labelLarge.weight
            color: root.foreground
            elide: Text.ElideRight
        }
        StyledText {
            visible: root.shortcutText !== ""
            text: root.shortcutText
            textFormat: Text.PlainText
            font.family: Fonts.mono
            font.pixelSize: M3Tokens.scaledSize(M3Tokens.type.baseline.labelSmall.size)
            color: Appearance.colors.colOnSurfaceVariant
        }
        MaterialSymbol {
            visible: root.checkable
            opacity: root.checked ? 1 : 0
            text: "check"
            iconSize: M3Tokens.size.iconS
            color: root.foreground
        }
    }
}
