import QtQuick
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Row {
    id: root

    required property real budget
    required property bool canPin
    required property bool pinned
    required property bool canPaste
    required property bool busy
    required property string feedback

    signal copyRequested
    signal pasteRequested
    signal pinRequested
    signal deleteRequested
    signal moreRequested

    spacing: M3Tokens.spacing.extraSmall
    readonly property real step: M3Tokens.size.controlXS + spacing
    readonly property bool hasFeedback: feedback === "copied" || feedback === "pasted" || feedback === "error"

    MaterialSymbol {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.hasFeedback
        text: root.feedback === "error" ? "error" : "check_circle"
        iconSize: M3Tokens.size.iconM
        color: root.feedback === "error" ? M3Tokens.color.m3error : M3Tokens.color.m3primary
        Accessible.name: root.feedback === "error" ? I18n.tr("Failed") : I18n.tr("Copied")
    }

    ClipboardTool {
        visible: !root.hasFeedback && root.canPin && root.budget >= root.step * 4
        icon: "keep"
        toggleable: true
        checked: root.pinned
        accessibleName: root.pinned ? I18n.tr("Unpin (Ctrl+P)") : I18n.tr("Pin (Ctrl+P)")
        enabled: !root.busy
        onClicked: root.pinRequested()
    }

    ClipboardTool {
        visible: !root.hasFeedback && root.canPaste && root.budget >= root.step * 3
        icon: "content_paste"
        accessibleName: I18n.tr("Paste (Enter)")
        enabled: !root.busy
        onClicked: root.pasteRequested()
    }

    ClipboardTool {
        visible: !root.hasFeedback && root.budget >= root.step * 2
        icon: "content_copy"
        accessibleName: I18n.tr("Copy")
        enabled: !root.busy
        onClicked: root.copyRequested()
    }

    ClipboardTool {
        visible: !root.hasFeedback && !root.pinned && root.budget >= root.step * 5
        icon: "delete"
        accessibleName: I18n.tr("Delete (Del)")
        enabled: !root.busy
        onClicked: root.deleteRequested()
    }

    ClipboardTool {
        visible: !root.hasFeedback
        icon: "more_horiz"
        accessibleName: I18n.tr("More actions")
        enabled: !root.busy
        onClicked: root.moreRequested()
    }
}
