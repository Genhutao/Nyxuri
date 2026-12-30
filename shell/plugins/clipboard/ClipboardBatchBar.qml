import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Rectangle {
    id: root

    required property ClipboardBatchBackend controller
    required property var entries
    readonly property bool compact: width < Math.max(M3Tokens.dp(420), M3Tokens.scaledSize(420))
    readonly property string separator: [I18n.tr("New line"), I18n.tr("Space"), I18n.tr("Comma")][controller.separatorIndex]
    readonly property string symbol: ["keyboard_return", "space_bar", "format_list_numbered"][controller.separatorIndex]
    readonly property int hiddenCount: {
        if (!visible || !controller.count)
            return 0;
        return controller.ids.filter(id => !entries.some(row => row.id === id)).length;
    }

    Layout.fillWidth: true
    implicitHeight: controls.implicitHeight + M3Tokens.padding.small
    color: M3Tokens.color.m3surfaceContainerHigh
    radius: M3Tokens.shape.large

    RowLayout {
        id: controls
        anchors.fill: parent
        anchors.leftMargin: M3Tokens.padding.medium
        anchors.rightMargin: M3Tokens.padding.small
        spacing: M3Tokens.spacing.extraSmall

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: M3Tokens.spacing.none

            M3.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                role: "labelLarge"
                emphasized: true
                elide: Text.ElideRight
                text: root.controller.active ? I18n.tr("Reading text…") : I18n.tr("%1 selected").arg(root.controller.count)
                color: M3Tokens.color.m3primary
            }

            M3.Label {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                role: "bodySmall"
                color: M3Tokens.color.m3onSurfaceVariant
                text: root.hiddenCount ? I18n.tr("%1 hidden by filters").arg(root.hiddenCount)
                     : root.compact ? root.separator : I18n.tr("Ctrl+M to select · Enter to copy in order")
                elide: Text.ElideRight
            }
        }

        M3.Button {
            id: separatorButton
            size: "xs"
            variant: "tonal"
            icon: root.symbol
            text: root.compact ? "" : root.separator
            enabled: !root.controller.active
            accessibleName: I18n.tr("Change separator (Ctrl+,) · %1").arg(root.separator)
            onClicked: root.controller.changeSeparator()
            PopupToolTip {
                extraVisibleCondition: separatorButton.hovered
                text: separatorButton.accessibleName
            }
        }

        M3.Button {
            id: copyButton
            size: "xs"
            icon: "content_copy"
            text: root.compact ? "" : I18n.tr("Copy")
            accessibleName: I18n.tr("Copy selected text")
            enabled: root.controller.count > 0 && !root.controller.active
            onClicked: root.controller.submit()
            PopupToolTip {
                extraVisibleCondition: copyButton.hovered
                text: copyButton.accessibleName
            }
        }

        ClipboardTool {
            icon: "close"
            accessibleName: I18n.tr("Cancel selection (Esc)")
            onClicked: root.controller.cancel()
        }
    }
}
