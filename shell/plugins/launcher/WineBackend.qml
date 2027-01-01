pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import qs.services

// Only an explicitly selected program creates a dialog, process or timeout.
// A different search generation invalidates both the inspection and the choice.
Loader {
    id: root

    active: false
    property string filename: ""
    property int generation: -1
    readonly property bool current: active && enabled && generation === FileSearchService.generation && FileSearchService.canExecute(filename)

    signal dismissed
    signal launched

    function reviewProgram(path) {
        if (!enabled || active || !FileSearchService.canExecute(path))
            return false;
        filename = path;
        generation = FileSearchService.generation;
        active = true;
        return true;
    }

    function dismiss() {
        if (!active)
            return;
        active = false;
        filename = "";
        generation = -1;
        dismissed();
    }

    onCurrentChanged: {
        if (active && !current)
            Qt.callLater(() => {
                if (!root.current)
                    root.dismiss();
            });
    }
    onLoaded: item.present()

    sourceComponent: Item {
        id: session

        property var plan: ({})
        property string phase: ""
        property bool collected: false
        property bool exited: false
        property int exitCode: -1
        readonly property bool live: root.current && root.item === session

        function present() {
            dialog.open();
            // Loader.activeChanged follows loaded for synchronous creation.
            Qt.callLater(session.submit, "inspect");
        }

        function submit(action) {
            if (!live || phase || process.running)
                return;
            const argv = ["python3", "-I", Paths.scriptPath("system", "launcher-wine.py"), action, root.filename];
            if (action !== "inspect") {
                if (!plan.stamp || (action !== "verify" && (action !== "launch" || plan.status !== "ready")))
                    return;
                argv.push(plan.stamp);
            }
            phase = action;
            collected = false;
            exited = false;
            exitCode = -1;
            process.command = argv;
            timeout.restart();
            process.running = true;
        }

        function validReview(reply) {
            return reply && reply.path === root.filename && typeof reply.stamp === "string" && /^[0-9a-f]{64}$/.test(reply.stamp)
                    && typeof reply.prefix === "string"
                    && ["ready", "missing-wine", "missing-prefix", "invalid-runner", "needs-win64"].includes(reply.status)
                    && (reply.status !== "ready" || (reply.prefix.startsWith("/") && typeof reply.command === "string" && reply.command.length > 0));
        }

        function finish() {
            if (!live || !phase || !collected || !exited)
                return;
            timeout.stop();
            const action = phase;
            let reply = null;
            if (exitCode === 0) {
                try {
                    reply = JSON.parse(output.text);
                } catch (e) {
                    reply = null;
                }
            }
            if (action === "inspect" && validReview(reply)) {
                plan = reply;
                phase = "";
                return;
            }
            if ((action === "launch" && reply?.status === "started") || (action === "verify" && reply?.status === "verified")) {
                const path = root.filename;
                root.dismiss();
                if (action === "launch")
                    root.launched();
                else
                    FileSearchService.execute(path, false, true);
                return;
            }
            plan = {status: reply?.status === "changed" ? "changed" : reply?.status === "invalid" ? "invalid" : "failed"};
            phase = "";
        }

        WineReviewDialog {
            id: dialog
            filename: root.filename
            plan: session.plan
            phase: session.phase
            onRunRequested: session.submit("launch")
            onDefaultRequested: session.submit("verify")
            onClosed: if (root.item === session) root.dismiss()
        }

        Timer {
            id: timeout
            interval: 4000
            onTriggered: {
                session.plan = {status: session.phase === "launch" ? "unknown" : "failed"};
                session.phase = "";
                process.running = false;
            }
        }

        Process {
            id: process
            stdout: StdioCollector {
                id: output
                onStreamFinished: {
                    session.collected = true;
                    session.finish();
                }
            }
            onExited: code => {
                session.exitCode = code;
                session.exited = true;
                session.finish();
            }
        }

        Component.onDestruction: {
            if (timeout)
                timeout.stop();
            if (process)
                process.running = false;
        }
    }
}
