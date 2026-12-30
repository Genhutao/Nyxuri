import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Item {
    id: root

    signal revealRequested
    signal closeRequested

    ClipboardTool {
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: M3Tokens.padding.medium
        icon: "close"
        accessibleName: I18n.tr("Close")
        onClicked: root.closeRequested()
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(M3Tokens.dp(440), root.width - M3Tokens.padding.extraLarge * 2)
        spacing: M3Tokens.spacing.medium

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: M3Tokens.size.controlL
            implicitHeight: M3Tokens.size.controlL
            radius: M3Tokens.shape.extraExtraLarge
            color: M3Tokens.color.m3tertiaryContainer
            visible: root.height >= M3Tokens.dp(360)

            MaterialSymbol {
                anchors.centerIn: parent
                text: "visibility_off"
                iconSize: M3Tokens.size.iconXL
                color: M3Tokens.color.m3onTertiaryContainer
            }
        }

        M3.Label {
            Layout.fillWidth: true
            role: "titleLarge"
            emphasized: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: I18n.tr("History hidden")
        }

        M3.Label {
            Layout.fillWidth: true
            role: "bodyMedium"
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: M3Tokens.color.m3onSurfaceVariant
            text: I18n.tr("New copies are still saved. Press Ctrl+H to show history again.")
        }

        M3.Button {
            Layout.alignment: Qt.AlignHCenter
            text: I18n.tr("Show history")
            icon: "visibility"
            onClicked: root.revealRequested()
        }
    }
}
