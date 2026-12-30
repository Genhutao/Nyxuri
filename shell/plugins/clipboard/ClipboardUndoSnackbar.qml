import QtQuick
import qs.commons
import qs.services
import qs.commons.i18n
import qs.ui.m3 as M3

M3.Button {
    id: root

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: M3Tokens.padding.large
    visible: enabled && ClipboardService.lastUndoToken !== ""
    size: "s"
    text: I18n.tr("Deleted · Undo (Ctrl+Z)")
    icon: "undo"
    z: 25
    onClicked: ClipboardService.undoDelete()
}
