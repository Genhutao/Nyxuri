import QtQuick
import qs.commons
import qs.commons.i18n
import qs.services
import qs.ui

// Right-click progressive-disclosure context menu with shortcut labels
StyledMenu {
    id: root

    property var menuEntry: null
    property bool notesMode: false
    readonly property bool isImageOrBinary: menuEntry ? (menuEntry.payloadKind === "image" || menuEntry.payloadKind === "binary") : false
    readonly property bool isPinned: menuEntry ? (!!menuEntry.isPin || !!menuEntry.pinned) : false

    signal activateRequested(bool keepOpen, bool plainText, bool autoPaste)
    signal previewRequested
    signal markRequested
    signal pinRequested
    signal deleteRequested

    width: Math.min(Math.max(M3Tokens.dp(280), M3Tokens.scaledSize(268)), parent ? parent.width - M3Tokens.padding.large : implicitWidth)
    height: Math.min(implicitHeight, parent ? parent.height - M3Tokens.padding.large : implicitHeight)

    StyledMenuItem {
        visible: ClipboardService.canPaste
        iconName: "content_paste"
        text: I18n.tr("Paste")
        shortcutText: "Enter"
        onTriggered: root.activateRequested(false, false, true)
    }

    StyledMenuItem {
        visible: ClipboardService.canPaste && !root.isImageOrBinary
        iconName: "notes"
        text: I18n.tr("Paste plain text")
        shortcutText: "Ctrl+Shift+V"
        onTriggered: root.activateRequested(false, true, true)
    }

    StyledMenuItem {
        iconName: "content_copy"
        text: I18n.tr("Copy")
        onTriggered: root.activateRequested(false, false, false)
    }

    StyledMenuItem {
        iconName: "library_add_check"
        text: I18n.tr("Copy & keep open")
        shortcutText: "Shift+Enter"
        onTriggered: root.activateRequested(true, false, false)
    }

    StyledMenuItem {
        visible: root.notesMode
        iconName: "visibility"
        text: I18n.tr("Quick preview")
        shortcutText: "Space"
        onTriggered: root.previewRequested()
    }

    StyledMenuItem {
        visible: root.menuEntry?.payloadKind === "text"
        iconName: "checklist"
        text: I18n.tr("Select text")
        shortcutText: "Ctrl+M"
        onTriggered: root.markRequested()
    }

    StyledMenuItem {
        visible: !root.isImageOrBinary
        iconName: "keep"
        text: root.isPinned ? I18n.tr("Unpin") : I18n.tr("Pin")
        shortcutText: "Ctrl+P"
        onTriggered: root.pinRequested()
    }

    StyledMenuItem {
        visible: !root.isImageOrBinary
        iconName: "notes"
        text: I18n.tr("Plain text")
        shortcutText: "Ctrl+Shift+C"
        onTriggered: root.activateRequested(false, true, false)
    }

    StyledMenuItem {
        visible: !root.isPinned
        iconName: "delete"
        destructive: true
        text: I18n.tr("Delete")
        shortcutText: "Del"
        onTriggered: root.deleteRequested()
    }
}
