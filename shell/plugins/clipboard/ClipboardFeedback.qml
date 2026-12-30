import QtQuick
import qs.services
import qs.commons.i18n

// One owner of outstanding actions and feedback timers. The panel owns the
// eventual paste after its reveal transition has released keyboard focus.
Item {
    id: root

    required property bool listening
    property string phase: "idle"
    property string entryId: ""
    property string error: ""
    property bool keepOpen: false
    property string pasteShortcut: ""
    readonly property bool busy: ClipboardService.actionRunning || phase === "copying" || phase === "pasting" || phase === "pasted" || (phase === "copied" && !keepOpen)

    signal closeRequested
    signal pasteRequested(string id, string shortcut)
    signal selectionCopied

    visible: false
    onListeningChanged: if (!listening) reset()

    function reset(): void {
        settle.stop();
        phase = "idle";
        entryId = "";
        error = "";
        keepOpen = false;
        pasteShortcut = "";
    }

    function fail(message: string): void {
        if (!listening)
            return;
        reset();
        phase = "error";
        error = message || I18n.tr("Clipboard operation failed");
        settle.interval = 4500;
        settle.restart();
    }

    function copyText(value: string, joined: bool): void {
        if (!listening || !value || busy)
            return;
        reset();
        phase = "copying";
        entryId = joined ? "joined" : "text";
        keepOpen = true;
        const ok = joined ? ClipboardService.restoreJoinedText(value) : ClipboardService.restoreText(value);
        if (!ok)
            fail(I18n.tr("Copy failed"));
    }

    function activate(id: string, stay: bool, plainText: bool, autoPaste: bool): void {
        if (!listening || !id || busy)
            return;
        if (!ClipboardService.canRestore) {
            fail(I18n.tr("Clipboard restore is unavailable"));
            return;
        }
        reset();
        const paste = autoPaste && !stay && ClipboardService.canPaste;
        phase = paste ? "pasting" : "copying";
        entryId = id;
        keepOpen = stay;
        if (paste)
            pasteShortcut = ClipboardService.resolvePasteShortcut();
        if (!ClipboardService.restore(id, plainText))
            fail(I18n.tr("Copy failed"));
    }

    Connections {
        target: ClipboardService
        enabled: root.listening

        function onRestored(id) {
            if ((root.phase !== "copying" && root.phase !== "pasting") || String(id) !== root.entryId)
                return;
            if (root.phase === "pasting") {
                root.phase = "pasted";
                root.pasteRequested(String(id), root.pasteShortcut);
                return;
            }
            root.phase = "copied";
            if (root.entryId === "joined")
                root.selectionCopied();
            settle.interval = root.keepOpen ? 800 : 180;
            settle.restart();
        }

        function onActionFailed(action, id, code, message) {
            root.fail(String(message || I18n.tr("Clipboard operation failed")));
        }
    }

    Timer {
        id: settle
        onTriggered: {
            if (root.phase === "copied" && !root.keepOpen)
                root.closeRequested();
            else
                root.reset();
        }
    }
}
