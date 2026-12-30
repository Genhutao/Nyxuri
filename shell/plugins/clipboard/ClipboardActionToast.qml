import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.ui
import qs.commons.i18n
import qs.ui.m3 as M3

Rectangle {
    id: root

    property string actionError: ""
    property bool copied: false
    readonly property color ink: copied ? M3Tokens.color.m3inverseOnSurface : M3Tokens.color.m3onErrorContainer

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: M3Tokens.padding.large + (ClipboardService.lastUndoToken ? M3Tokens.size.touchTarget + M3Tokens.spacing.small : 0)
    visible: root.copied || root.actionError !== ""
    width: Math.min(parent.width - M3Tokens.padding.extraLarge, actionErrorRow.implicitWidth + M3Tokens.padding.large * 2)
    implicitHeight: Math.max(M3Tokens.size.controlS, actionErrorRow.implicitHeight + M3Tokens.padding.medium)
    radius: M3Tokens.shape.large
    color: copied ? M3Tokens.color.m3inverseSurface : M3Tokens.color.m3errorContainer
    z: 26

    RowLayout {
        id: actionErrorRow
        anchors.fill: parent
        anchors.leftMargin: M3Tokens.padding.large
        anchors.rightMargin: M3Tokens.padding.large
        spacing: M3Tokens.spacing.small

        MaterialSymbol {
            text: root.copied ? "check" : "error"
            iconSize: M3Tokens.size.iconS
            color: root.ink
        }

        M3.Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: root.copied ? I18n.tr("Copied") : root.actionError
            textFormat: Text.PlainText
            role: "labelLarge"
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            color: root.ink
        }
    }
}
