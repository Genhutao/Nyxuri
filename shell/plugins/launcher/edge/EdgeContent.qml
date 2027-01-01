pragma ComponentBehavior: Bound

import QtQuick
import qs.commons
import qs.commons.i18n

// Fork & Trim from references/caelestia/modules/launcher/Content.qml
// Exact Caelestia layout: ContentList above EdgeSearchBar at bottom.
Item {
    id: root

    required property string mode
    required property string query
    required property string providerQuery
    property bool quickKeys: false
    property bool presented: true
    property bool reviewOpen: false
    onReviewOpenChanged: if (reviewOpen) quickKeys = false
    property bool appsHaveMore: false
    signal appsMoreRequested
    property string error: ""
    required property var results
    required property int selectedIndex
    required property real maxHeight
    required property real maxWidth
    property bool loading: false

    signal queryEdited(string text)
    signal selectionMoved(int delta)
    signal selectionRequested(int index)
    signal activationRequested(int index)
    signal revealRequested(int index)
    signal copyRequested(int index)
    signal accepted
    signal modeCycleRequested(int delta)
    signal modeSelected(string targetMode)
    signal closeRequested

    function focusInput(): void {
        if (!reviewOpen)
            search.forceInputFocus();
    }

    function clearInput(): void {
        search.clear();
    }

    readonly property int padding: M3Tokens.padding.large

    implicitWidth: Math.min(maxWidth, contentList.implicitWidth + padding * 2)
    implicitHeight: Math.min(maxHeight, search.height + contentList.implicitHeight + padding * 3)

    EdgeContentList {
        id: contentList
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: search.top
        anchors.bottomMargin: root.padding
        mode: root.mode
        presented: root.presented
        query: root.providerQuery
        results: root.results
        selectedIndex: root.selectedIndex
        maxHeight: Math.max(0, root.maxHeight - search.height - root.padding * 3)
        maxWidth: Math.max(0, root.maxWidth - root.padding * 2)
        loading: root.loading
        error: root.error
        quickKeys: root.quickKeys
        appsHaveMore: root.appsHaveMore
        onAppsMoreRequested: root.appsMoreRequested()
        onSelectionRequested: idx => root.selectionRequested(idx)
        onActivationRequested: idx => root.activationRequested(idx)
        onRevealRequested: idx => root.revealRequested(idx)
        onCopyRequested: idx => root.copyRequested(idx)
        onMenuClosed: root.focusInput()
    }

    EdgeSearchBar {
        id: search
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.padding
        text: root.query
        modeBadge: {
            switch (root.mode) {
            case "wallpapers": return I18n.tr("Wallpapers");
            case "files": return I18n.tr("Files");
            case "commands": return I18n.tr("Commands");
            case "web": return I18n.tr("Web");
            case "actions": return I18n.tr("Actions");
            case "settings": return I18n.tr("Settings");
            case "calculator": return I18n.tr("Calculator");
            default: return "";
            }
        }
        placeholderText: {
            switch (root.mode) {
            case "wallpapers": return I18n.tr("Search wallpapers");
            case "files": return I18n.tr("Search files and folders");
            case "commands": return I18n.tr("Run a command");
            case "web": return I18n.tr("Search the web");
            case "actions": return I18n.tr("Search actions");
            case "settings": return I18n.tr("Search settings");
            case "calculator": return I18n.tr("Enter a supported expression");
            default: return I18n.tr("Search apps, or type \"/\" for commands");
            }
        }

        onEdited: text => {
            if (text !== root.query)
                root.queryEdited(text);
        }
        onClearModeRequested: root.modeSelected("apps")
        onComposingChanged: if (composing) root.quickKeys = false
        onKeyReleased: event => root.quickKeys = event.key !== Qt.Key_Alt && (event.modifiers & Qt.AltModifier) !== 0
        onKeyRouted: event => {
            const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
            const shift = (event.modifiers & Qt.ShiftModifier) !== 0;
            const modifiers = event.modifiers & ~Qt.KeypadModifier;
            root.quickKeys = event.key === Qt.Key_Alt || (modifiers & Qt.AltModifier) !== 0;
            if (modifiers === Qt.AltModifier && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                if (!event.isAutoRepeat && event.key - Qt.Key_1 < root.results.length)
                    root.activationRequested(event.key - Qt.Key_1);
                event.accepted = true;
            } else if (root.mode === "files" && modifiers === (Qt.ControlModifier | Qt.ShiftModifier) && event.key === Qt.Key_C) {
                if (!event.isAutoRepeat)
                    root.copyRequested(root.selectedIndex);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (!event.isAutoRepeat && root.mode === "files" && modifiers === Qt.ControlModifier)
                    root.revealRequested(root.selectedIndex);
                else if (!event.isAutoRepeat && modifiers === Qt.NoModifier)
                    root.accepted();
                event.accepted = true;
            } else if (event.key === Qt.Key_Escape) {
                if (search.text.length > 0)
                    search.clear();
                else if (root.mode !== "apps")
                    root.modeSelected("apps");
                else
                    root.closeRequested();
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P))) {
                root.selectionMoved(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                root.selectionMoved(1);
                event.accepted = true;
            } else if (root.mode === "wallpapers" && event.key === Qt.Key_Left && !ctrl) {
                root.selectionMoved(-1);
                event.accepted = true;
            } else if (root.mode === "wallpapers" && event.key === Qt.Key_Right && !ctrl) {
                root.selectionMoved(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
                root.selectionMoved((event.key === Qt.Key_PageUp ? -1 : 1) * contentList.pageSize);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Tab) {
                root.modeCycleRequested(event.key === Qt.Key_Backtab || shift ? -1 : 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Backspace && !event.isAutoRepeat && search.text.length === 0 && root.mode !== "apps") {
                root.modeSelected("apps");
                event.accepted = true;
            }
        }
    }

}
