pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.commons.i18n
import qs.services
import "ClipboardSelection.js" as Selection

// Reads are cancellable. Only the live window can publish a complete result.
Loader {
    id: root

    required property bool contextActive
    required property var byId
    property bool selecting: false
    property var ids: []
    property int separatorIndex: 0
    readonly property int count: ids.length
    readonly property int limit: Selection.LIMIT
    property string _request: ""
    property var _originals: []

    signal failed(string message)
    signal textReady(string value)

    active: false
    visible: false

    function cancel(): void {
        active = false;
        _request = "";
        ids = [];
        _originals = [];
        selecting = false;
    }

    function changeSeparator(): void {
        if (!active)
            separatorIndex = (separatorIndex + 1) % Selection.SEPARATORS.length;
    }

    function toggle(entry, extend): void {
        if (!contextActive || active)
            return;
        const result = Selection.toggle(ids, entry, extend);
        if (result.error) {
            failed(result.error === "limit" ? I18n.tr("Select up to %1 items").arg(limit) : I18n.tr("Only text can be combined"));
            return;
        }
        selecting = true;
        ids = result.ids;
        _originals = Selection.originals(ids, byId);
    }

    function invalidate(): void {
        cancel();
        failed(I18n.tr("Selection changed. Select items again."));
    }

    function validate(): void {
        if (count && !Selection.stillSelected(ids, byId, _originals))
            invalidate();
    }

    function submit(): void {
        if (!count || active || !contextActive || ClipboardService.actionRunning)
            return;
        _request = Selection.request(ids, byId, separatorIndex);
        if (!_request || !Selection.stillSelected(ids, byId, _originals)) {
            invalidate();
            return;
        }
        active = true;
    }

    function finish(code: int, output: string): void {
        if (!active || !contextActive)
            return;
        const unchanged = _request === Selection.request(ids, byId, separatorIndex);
        active = false;
        _request = "";
        if (!unchanged) {
            invalidate();
            return;
        }
        if (code === 0) {
            let text = "";
            try {
                text = JSON.parse(output);
            } catch (e) {}
            if (typeof text === "string" && text.length) {
                textReady(text);
                return;
            }
        }
        if (code === 3)
            failed(I18n.tr("Text exceeds 256 KiB per item or 1 MiB in total"));
        else if (code === 5)
            failed(I18n.tr("Only text can be combined"));
        else if (code === 6)
            failed(I18n.tr("Reading clipboard items timed out"));
        else
            failed(I18n.tr("Could not read every item. Nothing was copied."));
    }

    onContextActiveChanged: if (!contextActive) cancel()
    onByIdChanged: validate()

    sourceComponent: Item {
        id: job

        property bool exited: false
        property bool collected: false
        property int exitCode: -1

        function complete(): void {
            if (collected && exited && root.item === job)
                root.finish(exitCode, output.text);
        }

        Component.onCompleted: {
            timeout.start();
            process.running = true;
        }
        Component.onDestruction: {
            if (timeout)
                timeout.stop();
            if (process)
                process.running = false;
        }

        Timer {
            id: timeout
            interval: 6500
            onTriggered: if (root.item === job) root.finish(6, "")
        }

        Process {
            id: process

            command: ["python3", Paths.systemScriptsDir + "/clipboard-ops.py", "prepare-join"]
            environment: ({"XDG_CACHE_HOME": Paths.xdgCacheHome})
            stdinEnabled: true
            onRunningChanged: {
                if (running) {
                    write(root._request);
                    stdinEnabled = false;
                }
            }
            stdout: StdioCollector {
                id: output
                onStreamFinished: {
                    job.collected = true;
                    job.complete();
                }
            }
            onExited: code => {
                job.exitCode = code;
                job.exited = true;
                job.complete();
            }
        }
    }
}
