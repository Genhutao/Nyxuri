import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.commons
import qs.commons.i18n
import qs.ui
import qs.ui.m3 as M3

Popup {
    id: root

    required property string filename
    required property var plan
    required property string phase
    readonly property bool committing: phase === "launch" || phase === "verify"
    readonly property bool ready: plan.status === "ready"
    readonly property bool showPrefix: !!plan.prefix && plan.status !== "missing-wine" && plan.status !== "invalid-runner"
    readonly property bool choiceEnabled: !!plan.stamp && phase === "" && !clickGuard.running
    readonly property string feedback: {
        if (!plan.status || phase === "inspect")
            return I18n.tr("Checking Wine…");
        if (committing)
            return I18n.tr("Opening program…");
        switch (plan.status) {
        case "ready":
            return "";
        case "missing-wine":
            return I18n.tr("Wine was not found in PATH. You can still use your default app.");
        case "invalid-runner":
            return I18n.tr("NYXURI_WINE_RUNNER must point to an executable Wine loader. Check its absolute path.");
        case "needs-win64":
            return I18n.tr("This program needs a 64-bit Wine prefix. Set WINEPREFIX before starting the shell.");
        case "missing-prefix":
            return I18n.tr("Wine needs an existing prefix. Set WINEPREFIX before starting the shell.");
        case "invalid":
            return I18n.tr("Choose a readable Windows EXE file. Links and invalid programs are blocked.");
        case "changed":
            return I18n.tr("The file or Wine settings changed. Review the program again.");
        case "unknown":
            return I18n.tr("No launch confirmation. Check your running apps before trying again.");
        default:
            return I18n.tr("Could not check or start the program.");
        }
    }

    signal runRequested
    signal defaultRequested

    parent: Overlay.overlay
    anchors.centerIn: parent
    modal: true
    focus: true
    dim: true
    closePolicy: committing ? Popup.NoAutoClose : Popup.CloseOnEscape
    padding: width < M3Tokens.dp(420) ? M3Tokens.padding.large : M3Tokens.padding.extraLarge
    width: Math.min(M3Tokens.dp(560), Math.max(1, (parent?.width || 0) - M3Tokens.spacing.large * 2))
    height: Math.min(body.implicitHeight + actions.implicitHeight + layout.spacing + padding * 2,
                     Math.max(1, (parent?.height || 0) - M3Tokens.spacing.large * 2))

    onAboutToShow: {
        viewport.contentY = 0;
        clickGuard.restart();
    }
    onOpened: cancel.forceActiveFocus()

    // Never turn the second click on a result into consent to run it.
    Timer {
        id: clickGuard
        interval: Qt.styleHints.mouseDoubleClickInterval
    }

    Overlay.modal: Rectangle {
        color: Qt.alpha(M3Tokens.color.m3scrim, 0.45)
    }

    background: Rectangle {
        color: M3Tokens.color.m3surfaceContainerHigh
        radius: M3Tokens.shape.extraLarge
    }

    contentItem: ColumnLayout {
        id: layout
        spacing: M3Tokens.spacing.large

        Keys.onPressed: event => {
            if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) {
                const dy = event.key === Qt.Key_PageDown ? viewport.height : -viewport.height;
                viewport.contentY = Math.max(0, Math.min(viewport.contentHeight - viewport.height, viewport.contentY + dy));
                event.accepted = true;
            }
        }

        Flickable {
            id: viewport
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            contentWidth: width
            contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            clip: true
            ScrollBar.vertical: ScrollBar {}

            ColumnLayout {
                id: body
                width: viewport.width - M3Tokens.spacing.small
                spacing: M3Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: M3Tokens.spacing.medium

                    MaterialSymbol {
                        text: "shield"
                        iconSize: M3Tokens.size.iconM
                        color: M3Tokens.color.m3primary
                    }

                    M3.Label {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: I18n.tr("Open this Windows program?")
                        role: root.width < M3Tokens.dp(420) ? "titleMedium" : "headlineSmall"
                        wrapMode: Text.Wrap
                    }
                }

                M3.Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: I18n.tr("Only open programs you trust. Wine can access your files.")
                    color: M3Tokens.color.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                }

                M3.Label {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    visible: !!text
                    text: root.feedback
                    role: "bodyMedium"
                    color: !root.phase && (!root.plan.stamp || root.plan.status === "invalid-runner" || root.plan.status === "needs-win64")
                        ? M3Tokens.color.m3error : M3Tokens.color.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    implicitHeight: details.implicitHeight + M3Tokens.padding.medium * 2
                    color: M3Tokens.color.m3surfaceContainerLow
                    radius: M3Tokens.shape.large

                    Column {
                        id: details
                        anchors.fill: parent
                        anchors.margins: M3Tokens.padding.medium
                        spacing: M3Tokens.spacing.extraSmall

                        M3.Label {
                            text: (root.ready ? I18n.tr("Command") : I18n.tr("File"))
                                + (root.plan.machine ? " · " + root.plan.machine : "")
                            textFormat: Text.PlainText
                            role: "labelMedium"
                            color: M3Tokens.color.m3primary
                        }

                        M3.Label {
                            width: parent.width
                            text: root.ready ? root.plan.command : root.filename
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                        }

                        M3.Label {
                            visible: root.showPrefix
                            topPadding: M3Tokens.padding.small
                            text: "WINEPREFIX" + (root.plan.prefixArch ? " · " + root.plan.prefixArch : "")
                            textFormat: Text.PlainText
                            role: "labelMedium"
                            color: M3Tokens.color.m3primary
                        }

                        M3.Label {
                            width: parent.width
                            visible: root.showPrefix
                            text: root.plan.prefix || ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }

        GridLayout {
            id: actions
            Layout.alignment: Qt.AlignRight
            Layout.fillWidth: columns !== 3
            readonly property real firstRowWidth: cancel.implicitWidth + (system.visible ? system.implicitWidth + columnSpacing : 0)
            readonly property real totalWidth: firstRowWidth + (wine.visible ? wine.implicitWidth + columnSpacing : 0)
            columns: totalWidth <= layout.width ? 3 : firstRowWidth <= layout.width ? 2 : 1
            columnSpacing: M3Tokens.spacing.small
            rowSpacing: M3Tokens.spacing.small

            M3.Button {
                id: cancel
                Layout.fillWidth: actions.columns !== 3
                text: I18n.tr("Cancel")
                variant: "text"
                enabled: !root.committing
                onClicked: root.close()
            }

            M3.Button {
                id: system
                visible: !!root.plan.stamp
                Layout.fillWidth: actions.columns !== 3
                text: I18n.tr("System default")
                variant: "tonal"
                enabled: root.choiceEnabled
                onClicked: root.defaultRequested()
            }

            M3.Button {
                id: wine
                visible: root.ready
                Layout.columnSpan: actions.columns === 2 ? 2 : 1
                Layout.fillWidth: actions.columns !== 3
                text: I18n.tr("Run with Wine")
                enabled: root.choiceEnabled && root.ready
                onClicked: root.runRequested()
            }
        }
    }
}
