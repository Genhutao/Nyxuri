pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.commons.i18n
import qs.services
import "./Calculator.js" as Calculator

// Each submitted expression owns its short-lived Process and timeout. A
// change of input or visibility drops that instance before accepting replies.
Loader {
    id: root

    required property bool requested
    required property string query
    readonly property string expression: requested ? Calculator.expression(query) : ""
    readonly property var argv: expression ? Calculator.command(Paths.stableKey, expression) : []
    readonly property string error: expression && !argv.length ? I18n.tr("Enter a supported expression") : item?.failure || ""
    readonly property string answer: item?.answer || ""
    readonly property bool loading: !!expression && !error && !answer
    readonly property var results: !answer ? [] : [{
            provider: "calculator", id: expression, title: answer,
            subtitle: I18n.tr("Press Enter to copy the result"), symbol: "calculate"
        }]
    active: false

    function copyResult(index) {
        if (!requested || index !== 0 || !answer || item?.input !== expression)
            return false;
        Quickshell.clipboardText = answer;
        return true;
    }

    function schedule() {
        debounce.stop();
        active = false;
        if (argv.length)
            debounce.restart();
    }

    onArgvChanged: schedule()
    Component.onCompleted: schedule()
    Component.onDestruction: debounce.stop()

    Timer {
        id: debounce
        interval: 220
        onTriggered: root.active = root.requested && root.argv.length > 0
    }

    sourceComponent: Item {
        id: request
        property string input: ""
        property string answer: ""
        property string failure: ""
        property bool exited: false
        property bool collected: false
        property int exitCode: -1

        function complete() {
            if (!exited || !collected || failure || !root.active || input !== root.expression)
                return;
            timeout.stop();
            const reply = Calculator.result(output.text, input, exitCode);
            if (reply.answer)
                answer = reply.answer;
            else
                failure = reply.invalid ? I18n.tr("Enter a supported expression") : I18n.tr("Current provider is unavailable");
        }

        Component.onCompleted: {
            request.input = root.expression;
            process.command = root.argv;
            timeout.restart();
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
            interval: 3000
            onTriggered: {
                request.failure = I18n.tr("Calculation timed out. Try again.");
                process.running = false;
            }
        }

        Process {
            id: process
            stdout: StdioCollector {
                id: output
                onStreamFinished: {
                    request.collected = true;
                    request.complete();
                }
            }
            onExited: code => {
                request.exitCode = code;
                request.exited = true;
                request.complete();
            }
        }
    }
}
