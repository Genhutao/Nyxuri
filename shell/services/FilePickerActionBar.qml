pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import qs.ui.m3 as M3
import qs.commons.i18n

M3.Surface {
    id: root

    property string selectedPath: ""
    property string selectedName: ""
    property bool selectedIsDir: false
    property bool selectedIsImage: false
    property bool selectionValid: false
    property string currentPath: ""
    property bool currentFolderIsSelection: false
    property string selectionPrompt: ""
    property string acceptLabel: ""
    property bool hasSelection: false
    readonly property string clearLabel: I18n.tr("Clear selection")
    readonly property bool compact: width < captions.implicitWidth + M3Tokens.dp(290)
    readonly property string status: root.selectedPath === ""
        ? (root.currentFolderIsSelection ? I18n.tr("Current folder: %1").arg(root.currentPath) : root.selectionPrompt)
        : (root.selectedIsDir && !root.selectionValid ? I18n.tr("Double-click to open ") + root.selectedName : root.selectedName)

    signal clearRequested
    signal acceptRequested

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitHeight: Math.max(M3Tokens.dp(64), M3Tokens.size.touchTarget + M3Tokens.spacing.small)
    radius: M3Tokens.corner(23)
    tonalElevation: 3
    border.width: M3Tokens.surfaceBorders ? M3Tokens.size.divider : 0
    border.color: M3Tokens.surfaceBorder("transparent")

    M3.Label {
        id: captions
        visible: false
        role: "labelLarge"
        textFormat: Text.PlainText
        text: root.clearLabel + root.acceptLabel
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: M3Tokens.dp(8)
        spacing: M3Tokens.spacing.small

        M3.Surface {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.fillHeight: true
            radius: M3Tokens.innerRadius(root.radius, M3Tokens.dp(8))
            tonalElevation: 4

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.compact ? M3Tokens.spacing.small : M3Tokens.spacing.medium
                anchors.rightMargin: anchors.leftMargin
                spacing: M3Tokens.spacing.small

                MaterialSymbol {
                    visible: parent.width >= M3Tokens.dp(96)
                    text: root.currentFolderIsSelection || root.selectedIsDir ? "folder"
                        : root.selectedIsImage ? "image" : root.selectionValid ? "draft" : "info"
                    iconSize: M3Tokens.size.iconS
                    color: root.selectionValid ? M3Tokens.color.m3primary : M3Tokens.color.m3onSurfaceVariant
                }

                M3.Label {
                    id: statusLabel

                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    role: "bodySmall"
                    textFormat: Text.PlainText
                    text: root.compact && root.hasSelection ? root.selectedName
                        : root.compact && root.currentFolderIsSelection ? root.currentPath : root.status
                    color: M3Tokens.color.m3onSurfaceVariant
                    elide: Text.ElideMiddle
                    maximumLineCount: 1
                    Accessible.name: root.status
                }
            }

            HoverHandler {
                id: statusHover
            }
            PopupToolTip {
                extraVisibleCondition: statusHover.hovered && statusLabel.truncated
                text: root.selectedPath || root.status
                textFormat: Text.PlainText
            }
        }

        PickerActionButton {
            label: root.clearLabel
            icon: "close"
            variant: "tonal"
            enabled: root.hasSelection
            onClicked: root.clearRequested()
        }

        PickerActionButton {
            label: root.acceptLabel
            icon: "check"
            variant: "filled"
            enabled: root.selectionValid
            onClicked: root.acceptRequested()
        }
    }

    component PickerActionButton: M3.Button {
        id: actionButton

        required property string label

        text: root.compact ? "" : actionButton.label
        activeFocusOnTab: true
        accessibleName: actionButton.label
        minWidth: M3Tokens.size.touchTarget
        Layout.minimumWidth: implicitWidth
        Layout.preferredHeight: Math.max(containerHeight, M3Tokens.scaledSize(22) + M3Tokens.spacing.small)

        PopupToolTip {
            extraVisibleCondition: root.compact && actionButton.hovered
            text: actionButton.label
            textFormat: Text.PlainText
        }
    }
}
